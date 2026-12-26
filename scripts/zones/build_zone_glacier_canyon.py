import math
import os
import random
import sys

# ==============================================================================
# PRIMAL PS1 — ZONE 1: NORTH GLACIER CANYON SCENE BUILDER (.tscn + 1P Preview)
# Reads exact terrain elevation from scripts/generate_map.py (get_height) and
# writes an editable Godot 4 scene:
#   demo_godot/scenes/zones/zone_glacier_canyon.tscn
# Every modular piece references res://assets/kits/ice/*.glb as a PackedScene,
# so you can open it directly in Godot Editor to tweak any wall, spire or prop!
# ==============================================================================

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
SCRIPTS_ROOT = os.path.dirname(SCRIPT_DIR)
PROJECT_ROOT = os.path.dirname(SCRIPTS_ROOT)
if SCRIPTS_ROOT not in sys.path:
    sys.path.insert(0, SCRIPTS_ROOT)

# Import deterministic height & spine directly from generate_map.py (pure math, works outside Blender too!)
# Note: generate_map.py imports bpy/bmesh at top level, so we run this script via Blender Python
# OR fallback to importing inside Blender.
import generate_map as gmap

TSCN_OUT = os.path.join(PROJECT_ROOT, "demo_godot", "scenes", "zones", "zone_glacier_canyon.tscn")
RENDER_GATE = os.path.join(PROJECT_ROOT, "renders", "preview_zone1_gate.png")
RENDER_VISTA = os.path.join(PROJECT_ROOT, "renders", "preview_zone1_vista.png")
os.makedirs(os.path.dirname(TSCN_OUT), exist_ok=True)
os.makedirs(os.path.dirname(RENDER_GATE), exist_ok=True)

KIT_RESOURCES = {
    "wall_overhang": "res://assets/kits/ice/ice_wall_overhang.glb",
    "wall_sheer":    "res://assets/kits/ice/ice_wall_sheer.glb",
    "arch_gate":     "res://assets/kits/ice/ice_arch_gate.glb",
    "pillar":        "res://assets/kits/ice/ice_pillar_spire.glb",
    "boulder":       "res://assets/kits/ice/ice_boulder_cluster.glb",
    "cave":          "res://assets/kits/ice/ice_cave_portal.glb",
    "stag":          "res://assets/kits/ice/hero_stag_remains.glb",
    "snow_pine":     "res://assets/kits/ice/hero_windbent_snow_pine.glb",
    "campfire":      "res://assets/props/poi_campfire.glb",
    "sleeping_mat":  "res://assets/props/prop_sleeping_mat.glb",
}


def b2g_pos(bx, by, z_off=0.0):
    """Convert Blender (X, Y) -> grounded Godot Vector3 (gx, gy, gz)."""
    bz = gmap.get_height(bx, by) + z_off
    return (bx, bz, -by)


def yaw_for_front_dir_godot(fx, fz):
    """Godot Y-yaw (rad) so local +Z points along horizontal (fx, fz)."""
    return math.atan2(fx, fz)


def sample_spine(spine, s_frac):
    """Sample interpolated (bx, by, half_w, tx_b, ty_b) along polyline at fraction s_frac in [0, 1]."""
    pts = [(p[0], p[1], p[3]) for p in spine]
    lens = []
    tot = 0.0
    for i in range(len(pts) - 1):
        seg = math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1])
        lens.append(seg)
        tot += seg
    target = max(0.0, min(1.0, s_frac)) * tot
    acc = 0.0
    for i, seg in enumerate(lens):
        if acc + seg >= target or i == len(lens) - 1:
            t = (target - acc) / max(seg, 1e-6)
            t = max(0.0, min(1.0, t))
            ax, ay, aw = pts[i]
            bx, by, bw = pts[i + 1]
            dx, dy = bx - ax, by - ay
            dl = max(math.hypot(dx, dy), 1e-6)
            return (ax + dx * t, ay + dy * t, aw + (bw - aw) * t, dx / dl, dy / dl)
        acc += seg
    return pts[-1][0], pts[-1][1], pts[-1][2], 0.0, 1.0


def build_layout():
    """Return list of placement dicts: (group, name, kit_key, pos_g, rot_g, scale_g, bx, by, z_off)."""
    rng = random.Random(202612)
    spine = gmap.GLACIER_CANYON_SPINE
    items = []

    def add(group, name, kit_key, bx, by, z_off, yaw_g, pitch_g=0.0, roll_g=0.0, scale=(1.0, 1.0, 1.0)):
        if isinstance(scale, (int, float)):
            scale = (scale, scale, scale)
        pos_g = b2g_pos(bx, by, z_off)
        items.append({
            "group": group,
            "name": name,
            "kit": kit_key,
            "pos": pos_g,
            "rot": (pitch_g, yaw_g, roll_g),
            "scale": scale,
            "bx": bx,
            "by": by,
            "z_off": z_off,
        })

    # ==========================================================================
    # 1. CHOKEPOINT ICE ARCH GATE AT P1 (12.0, 272.0) + FLANKING BARRICADE WALLS
    # ==========================================================================
    p1x, p1y, _, t1x, t1y = sample_spine(spine, 0.20)
    # In Godot, canyon forward tangent is (t1x, -t1y)
    gate_yaw = yaw_for_front_dir_godot(t1x, -t1y)
    add("Gate", "Glacier_Arch_Gate_Main", "arch_gate", p1x, p1y, -0.4, gate_yaw, 0.0, 0.0, (1.06, 1.08, 1.05))

    # Left & right flank walls tightly sealing the pass on both sides of the arch!
    # Blender left normal = (-t1y, t1x), right normal = (t1y, -t1x)
    lx, ly = -t1y, t1x
    rx, ry = t1y, -t1x
    # West flank wing facing South-East toward approaching player
    w_bx, w_by = p1x + lx * 17.5 - t1x * 2.5, p1y + ly * 17.5 - t1y * 2.5
    add("Gate", "Gate_Flank_West_01", "wall_overhang", w_bx, w_by, -1.0,
        yaw_for_front_dir_godot(-t1x * 0.85 - lx * 0.5, t1y * 0.85 + ly * 0.5), 0.06, 0.0, (1.18, 1.10, 1.15))
    w2_bx, w2_by = p1x + lx * 31.0 - t1x * 5.0, p1y + ly * 31.0 - t1y * 5.0
    add("Gate", "Gate_Flank_West_02", "wall_sheer", w2_bx, w2_by, -1.2,
        yaw_for_front_dir_godot(-t1x * 0.9 - lx * 0.35, t1y * 0.9 + ly * 0.35), 0.03, 0.0, (1.22, 1.18, 1.15))
    # East flank wing sealing right side toward river bluff
    e_bx, e_by = p1x + rx * 17.5 - t1x * 2.0, p1y + ry * 17.5 - t1y * 2.0
    add("Gate", "Gate_Flank_East_01", "wall_overhang", e_bx, e_by, -1.0,
        yaw_for_front_dir_godot(-t1x * 0.85 - rx * 0.5, t1y * 0.85 + ry * 0.5), 0.06, 0.0, (1.16, 1.08, 1.15))
    e2_bx, e2_by = p1x + rx * 30.0 - t1x * 5.0, p1y + ry * 30.0 - t1y * 5.0
    add("Gate", "Gate_Flank_East_02", "wall_sheer", e2_bx, e2_by, -1.2,
        yaw_for_front_dir_godot(-t1x * 0.92 - rx * 0.3, t1y * 0.92 + ry * 0.3), 0.04, 0.0, (1.18, 1.12, 1.10))

    # Dramatic sentinel crystal spires flanking the gate approach (sunk firmly into steep slopes!)
    add("Gate", "Gate_Spire_Left", "pillar", p1x + lx * 11.5 - t1x * 6.5, p1y + ly * 11.5 - t1y * 6.5, -1.8, 0.45, 0.05, -0.06, (1.05, 1.12, 1.05))
    add("Gate", "Gate_Spire_Right", "pillar", p1x + rx * 11.2 - t1x * 5.8, p1y + ry * 11.2 - t1y * 5.8, -2.2, 2.35, 0.04, 0.05, (0.98, 1.08, 0.98))

    # ==========================================================================
    # 2. TOWERING OVERHANGING CATHEDRAL CORRIDOR (P1 -> P4: s = 0.26 .. 0.84)
    # Tight 13m wall spacing guarantees overlapping seams + dramatic narrow sky slit!
    # ==========================================================================
    corridor_steps = 10
    for i in range(corridor_steps):
        s = 0.25 + (0.61 * i / float(corridor_steps - 1))
        cx, cy, half_w, tx, ty = sample_spine(spine, s)
        # Left normal (West/SW side of corridor) and Right normal (East/NE side)
        nx_l, ny_l = -ty, tx
        nx_r, ny_r = ty, -tx

        # Keep floor 14.5m..18m clear so overhanging walls & hanging icicles stay cleanly outside the walkway!
        narrow_squeeze = 1.0 - 0.08 * math.sin(((s - 0.25) / 0.61) * math.pi)
        wall_off = max(12.2, (half_w + 3.4) * narrow_squeeze)

        for side_idx, (snx, sny, tag) in enumerate(((nx_l, ny_l, "West"), (nx_r, ny_r, "East"))):
            wbx = cx + snx * wall_off
            wby = cy + sny * wall_off
            # Wall front (+Z in Godot) MUST face INWARD toward corridor centerline!
            # Inward vector in Blender = (-snx, -sny) -> Godot = (-snx, +sny)
            yaw_in = yaw_for_front_dir_godot(-snx, sny) + rng.uniform(-0.10, 0.10)
            # Alternate overhang and sheer cliffs so rhythm feels organic, NEVER tiled!
            use_overhang = ((i + side_idx) % 3 != 2)
            # Leave dramatic sky light-gap slightly wider on East side at i == 7 (s ~ 0.72, right before Hero Vista!)
            if i == 7 and side_idx == 1:
                use_overhang = False
                wbx += snx * 3.2
                wby += sny * 3.2
            kit_key = "wall_overhang" if use_overhang else "wall_sheer"
            pitch_in = rng.uniform(0.05, 0.12) if use_overhang else rng.uniform(0.0, 0.05)
            roll_j = rng.uniform(-0.04, 0.04)
            sx = rng.uniform(1.06, 1.24)
            sy = rng.uniform(1.02, 1.26)
            sz = rng.uniform(1.00, 1.18)
            # Anchor wall base to corridor centerline floor height (never bury hanging icicles into snow!)
            floor_z = gmap.get_height(cx, cy)
            wall_z_off = (floor_z - 1.4) - gmap.get_height(wbx, wby)
            add("CorridorWalls", f"CanyonWall_{tag}_{i:02d}", kit_key, wbx, wby, wall_z_off, yaw_in, pitch_in, roll_j, (sx, sy, sz))

            # Tuck crystal spires & fallen ice boulders behind wall edge so corridor stays snag-free!
            if i % 2 == side_idx:
                sp_off = wall_off - 0.6
                add("Details", f"Corridor_Spire_{tag}_{i:02d}", "pillar",
                    cx + snx * sp_off, cy + sny * sp_off, -1.0,
                    rng.uniform(0.0, math.tau), rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06),
                    rng.uniform(0.72, 1.05))
            if (i + side_idx) % 2 == 0:
                bo_off = wall_off - 3.6
                add("Details", f"Corridor_Boulder_{tag}_{i:02d}", "boulder",
                    cx + snx * bo_off + tx * rng.uniform(-3.0, 3.0),
                    cy + sny * bo_off + ty * rng.uniform(-3.0, 3.0),
                    -0.35, rng.uniform(0.0, math.tau), rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08),
                    rng.uniform(0.75, 1.25))

    # ==========================================================================
    # 3. FROZEN AMPHITHEATER RING & DEEP GLACIER ICE CAVE AT P5 (-112, 396)
    # ==========================================================================
    p4x, p4y, _, _ = spine[4]
    p5x, p5y, _, _ = spine[5]
    # Cave mouth faces directly back toward P4!
    cave_fx_b, cave_fy_b = (p4x - p5x), (p4y - p5y)
    cave_yaw = yaw_for_front_dir_godot(cave_fx_b, -cave_fy_b)
    add("Basin", "Glacier_Ice_Cave_Main", "cave", p5x, p5y, -0.5, cave_yaw, 0.0, 0.0, (1.16, 1.14, 1.16))

    # Ring of towering glacial walls wrapping around the Frozen Basin behind & beside the cave!
    basin_cx, basin_cy = -98.0, 386.0
    cave_dir_ang = math.atan2(p5y - basin_cy, p5x - basin_cx)
    # Place walls around the amphitheater perimeter except the SE corridor entrance & WIDE cave mouth clearance!
    entrance_ang = math.atan2(p4y - 12.0 - basin_cy, p4x + 18.0 - basin_cx)
    for k in range(12):
        ang = math.tau * k / 12.0
        # Skip corridor entry opening (~65 deg arc) and generous cave opening (~64 deg arc) so ZERO walls block cave!
        d_ent = abs((ang - entrance_ang + math.pi) % math.tau - math.pi)
        d_cav = abs((ang - cave_dir_ang + math.pi) % math.tau - math.pi)
        if d_ent < 0.56 or d_cav < 0.56:
            continue
        rad = 28.0 if d_cav > 0.85 else 27.5
        wbx = basin_cx + math.cos(ang) * rad
        wby = basin_cy + math.sin(ang) * rad
        # Face inward toward amphitheater center
        yaw_in = yaw_for_front_dir_godot(-math.cos(ang), math.sin(ang))
        kit_k = "wall_sheer" if k % 2 == 0 else "wall_overhang"
        add("Basin", f"Basin_Wall_{k:02d}", kit_k, wbx, wby, -1.4, yaw_in,
            rng.uniform(0.02, 0.08), rng.uniform(-0.03, 0.03),
            (rng.uniform(1.12, 1.32), rng.uniform(1.08, 1.34), rng.uniform(1.05, 1.22)))

    # Framing ice spires set WELL WIDE beside cave mouth (never blocking walk-in entry!)
    cl = max(math.hypot(cave_fx_b, cave_fy_b), 1e-6)
    cfx, cfy = cave_fx_b / cl, cave_fy_b / cl
    crx, cry = cfy, -cfx
    add("Basin", "Cave_Guard_Spire_L", "pillar", p5x - crx * 14.8 + cfx * 6.0, p5y - cry * 14.8 + cfy * 6.0, -1.4, 0.8, 0.04, -0.05, (1.10, 1.15, 1.10))
    add("Basin", "Cave_Guard_Spire_R", "pillar", p5x + crx * 14.8 + cfx * 6.0, p5y + cry * 14.8 + cfy * 6.0, -1.4, 3.6, 0.05, 0.05, (1.05, 1.08, 1.05))

    # Real upgraded Campfire + Makeshift Hunter Sleeping Mat tucked inside the walkable Glacier Ice Cave!
    # Cave interior sits along (-cfx, -cfy) from P5, floor sits at cave origin z + 0.25m (~get_height(P5) - 0.25)
    cave_floor_y = gmap.get_height(p5x, p5y) - 0.22
    fire_bx, fire_by = p5x - cfx * 1.6, p5y - cfy * 1.6
    items.append({
        "group": "Basin",
        "name": "IceCave_Campfire",
        "kit": "campfire",
        "pos": (fire_bx, cave_floor_y, -fire_by),
        "rot": (0.0, cave_yaw, 0.0),
        "scale": (1.28, 1.28, 1.28),
        "bx": fire_bx, "by": fire_by, "z_off": 0.0,
    })
    mat_bx, mat_by = p5x - cfx * 4.4 + crx * 2.1, p5y - cfy * 4.4 + cry * 2.1
    items.append({
        "group": "Basin",
        "name": "IceCave_SleepingMat",
        "kit": "sleeping_mat",
        "pos": (mat_bx, cave_floor_y + 0.03, -mat_by),
        "rot": (0.0, cave_yaw - 0.45, 0.0),
        "scale": (1.12, 1.12, 1.12),
        "bx": mat_bx, "by": mat_by, "z_off": 0.0,
    })

    # ==========================================================================
    # 4. HERO FOCAL POINT (STAG REMAINS) + WINDBENT SNOW PINES + APPROACH TRANSITION
    # ==========================================================================
    # Hero foreground Stag Skull & sweeping antlers right where the light shaft hits at P4!
    stag_bx, stag_by = -80.5, 371.5
    # Three-quarter dramatic angle facing approaching player from P3 (-50, 344)
    stag_yaw = yaw_for_front_dir_godot((-50.0 - stag_bx), -(344.0 - stag_by)) + 0.34
    add("HeroProps", "Hero_Stag_Remains_Vista", "stag", stag_bx, stag_by, -0.06, stag_yaw, 0.02, -0.03, (1.35, 1.35, 1.35))

    # Secondary smaller ancient stag skull tucked to the left side of the canyon approach as ominous foreshadowing!
    add("HeroProps", "Approach_Stag_Warning", "stag", 16.5, 250.0, -0.05,
        yaw_for_front_dir_godot(0.55, 0.84), 0.05, 0.04, (0.90, 0.90, 0.90))

    # Wind-bent sub-arctic snow pines: transition approach (sparse -> framed) + amphitheater rim!
    pine_specs = [
        # Approach transition (30-50m before Ice Arch Gate)
        ( 35.0, 218.0, 0.4,  1.05),
        ( 12.0, 226.0, 2.2,  0.96),
        ( 36.5, 246.0, 5.1,  1.12),
        (  0.5, 248.0, 1.3,  1.02),
        ( 29.0, 261.0, 3.7,  0.92),
        # Amphitheater snowy ledges framing the Stag Vista & Ice Cave
        (-68.0, 386.0, 4.4,  1.08),
        (-95.0, 359.0, 1.1,  0.96),
        (-112.0, 372.0, 2.8, 1.02),
        (-86.0, 405.0, 5.5,  0.94),
    ]
    for idx, (pbx, pby, pyaw, pscl) in enumerate(pine_specs):
        add("HeroProps", f"Windbent_SnowPine_{idx:02d}", "snow_pine", pbx, pby, -0.35,
            pyaw, rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), pscl)

    # Transition frost boulders scattering from sparse (P0) to dense (P1 Gate) — kept WELL clear of cave mouth!
    approach_boulders = [
        ( 34.0, 228.0, 0.85),
        ( 16.5, 236.0, 0.95),
        ( 28.5, 249.0, 1.10),
        (  5.5, 257.0, 1.18),
        ( 23.0, 265.0, 1.05),
        ( -4.5, 286.0, 0.92),
        (-71.0, 360.0, 0.88),
        (-86.0, 383.0, 0.94),
    ]
    for idx, (bbx, bby, bscl) in enumerate(approach_boulders):
        add("Details", f"Transition_IceBoulder_{idx:02d}", "boulder", bbx, bby, -0.32,
            rng.uniform(0.0, math.tau), rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), bscl)

    return items


def write_godot_tscn(items):
    """Write a clean, human-editable Godot 4 scene file (zone_glacier_canyon.tscn)."""
    ext_keys = list(KIT_RESOURCES.keys())
    ext_id_map = {k: str(i + 1) for i, k in enumerate(ext_keys)}

    # Sub-resources:
    # 1..3: BoxShape3D / CylinderShape3D for ZoneAtmosphereArea
    # 4..5: QuadMesh + StandardMaterial3D for SnowfallParticles
    # 6..7: CylinderMesh + StandardMaterial3D for subtle Volumetric Canyon Light Shaft!
    load_steps = len(ext_keys) + 8

    lines = [
        f'[gd_scene load_steps={load_steps} format=3]',
        '',
    ]
    for k in ext_keys:
        lines.append(f'[ext_resource type="PackedScene" path="{KIT_RESOURCES[k]}" id="{ext_id_map[k]}"]')

    # Build grass exclusion circles along GLACIER_CANYON_SPINE so green meadow grass NEVER pokes into the ice canyon!
    excl_vec3s = []
    for bx, by, _, hw in gmap.GLACIER_CANYON_SPINE:
        excl_vec3s.append(f"Vector3({bx:.1f}, {-by:.1f}, {hw + 22.0:.1f})")
    excl_vec3s.append("Vector3(-102.0, -390.0, 48.0)")
    excl_str = ", ".join(excl_vec3s)

    # Compute key world points in Godot coords
    p2_g = b2g_pos(-16.0, 310.0, 14.0)
    p4_g = b2g_pos(-84.0, 374.0, 14.0)
    shaft_g = b2g_pos(-72.0, 362.0, 16.5)
    # Campfire inside the Glacier Ice Cave (slightly inside cave mouth along cave inward axis)
    p4x, p4y, _, _ = gmap.GLACIER_CANYON_SPINE[4]
    p5x, p5y, _, _ = gmap.GLACIER_CANYON_SPINE[5]
    dl = max(math.hypot(p4x - p5x, p4y - p5y), 1e-6)
    in_x, in_y = -(p4x - p5x) / dl, -(p4y - p5y) / dl  # pointing deeper into cave
    fire_g = b2g_pos(p5x + in_x * 2.5, p5y + in_y * 2.5, 0.45)

    lines += [
        '',
        '[sub_resource type="BoxShape3D" id="Box_Zone_Corridor1"]',
        'size = Vector3(54.0, 56.0, 86.0)',
        '',
        '[sub_resource type="BoxShape3D" id="Box_Zone_Corridor2"]',
        'size = Vector3(62.0, 56.0, 84.0)',
        '',
        '[sub_resource type="CylinderShape3D" id="Cyl_Zone_Basin"]',
        'height = 64.0',
        'radius = 52.0',
        '',
        '[sub_resource type="StandardMaterial3D" id="Mat_SnowFlake"]',
        'transparency = 1',
        'shading_mode = 0',
        'albedo_color = Color(0.92, 0.96, 1.0, 0.78)',
        'billboard_mode = 3',
        'billboard_keep_scale = true',
        '',
        '[sub_resource type="QuadMesh" id="Mesh_SnowFlake"]',
        'material = SubResource("Mat_SnowFlake")',
        'size = Vector2(0.18, 0.18)',
        '',
        '[sub_resource type="StandardMaterial3D" id="Mat_LightShaft"]',
        'transparency = 1',
        'blend_mode = 1',
        'cull_mode = 2',
        'depth_draw_mode = 2',
        'shading_mode = 0',
        'albedo_color = Color(0.62, 0.84, 1.0, 0.10)',
        '',
        '[sub_resource type="CylinderMesh" id="Mesh_LightShaft"]',
        'material = SubResource("Mat_LightShaft")',
        'top_radius = 2.6',
        'bottom_radius = 9.5',
        'height = 38.0',
        'radial_segments = 14',
        'cap_top = false',
        'cap_bottom = false',
        '',
        '[node name="Zone_Glacier_Canyon" type="Node3D"]',
        f'metadata/grass_exclusions = [{excl_str}]',
        'metadata/zone_id = "zone_glacier_canyon"',
        '',
        '[node name="Gate" type="Node3D" parent="."]',
        '[node name="CorridorWalls" type="Node3D" parent="."]',
        '[node name="Basin" type="Node3D" parent="."]',
        '[node name="HeroProps" type="Node3D" parent="."]',
        '[node name="Details" type="Node3D" parent="."]',
        '[node name="Atmosphere" type="Node3D" parent="."]',
        '',
    ]

    for it in items:
        px, py, pz = it["pos"]
        rx, ry, rz = it["rot"]
        sx, sy, sz = it["scale"]
        eid = ext_id_map[it["kit"]]
        lines += [
            f'[node name="{it["name"]}" parent="{it["group"]}" instance=ExtResource("{eid}")]',
            f'position = Vector3({px:.3f}, {py:.3f}, {pz:.3f})',
            f'rotation = Vector3({rx:.4f}, {ry:.4f}, {rz:.4f})',
            f'scale = Vector3({sx:.3f}, {sy:.3f}, {sz:.3f})',
            '',
        ]

    # Atmosphere Area3D + Light Shaft + Snowfall + Warm Cave Campfire Contrast!
    lines += [
        '[node name="ZoneAtmosphereArea" type="Area3D" parent="Atmosphere" groups=["zone_atmosphere"]]',
        'monitoring = true',
        'monitorable = false',
        'metadata/zone_name = "Hẻm Băng Bắc (Glacier Canyon)"',
        'metadata/fog_col = Color(0.46, 0.56, 0.66, 1.0)',
        'metadata/fog_den = 0.0068',
        'metadata/fog_scat = 0.22',
        'metadata/sun_col = Color(0.76, 0.85, 0.94, 1.0)',
        'metadata/sun_eng = 0.62',
        'metadata/amb_eng = 0.36',
        'metadata/sky_top = Color(0.18, 0.25, 0.34, 1.0)',
        'metadata/sky_hor = Color(0.48, 0.57, 0.66, 1.0)',
        '',
        '[node name="Shape_Corridor1" type="CollisionShape3D" parent="Atmosphere/ZoneAtmosphereArea"]',
        f'position = Vector3({p2_g[0]:.2f}, {p2_g[1]:.2f}, {p2_g[2]:.2f})',
        'rotation = Vector3(0.0, 0.52, 0.0)',
        'shape = SubResource("Box_Zone_Corridor1")',
        '',
        '[node name="Shape_Corridor2" type="CollisionShape3D" parent="Atmosphere/ZoneAtmosphereArea"]',
        f'position = Vector3(-56.0, {p4_g[1] - 4.0:.2f}, -350.0)',
        'rotation = Vector3(0.0, 0.78, 0.0)',
        'shape = SubResource("Box_Zone_Corridor2")',
        '',
        '[node name="Shape_Basin" type="CollisionShape3D" parent="Atmosphere/ZoneAtmosphereArea"]',
        f'position = Vector3(-98.0, {p4_g[1]:.2f}, -386.0)',
        'shape = SubResource("Cyl_Zone_Basin")',
        '',
        '[node name="Canyon_Light_Shaft" type="MeshInstance3D" parent="Atmosphere"]',
        f'position = Vector3({shaft_g[0]:.2f}, {shaft_g[1]:.2f}, {shaft_g[2]:.2f})',
        'rotation = Vector3(0.24, 0.42, -0.18)',
        'cast_shadow = 0',
        'mesh = SubResource("Mesh_LightShaft")',
        '',
        '[node name="Glacier_SkyGap_RimLight" type="OmniLight3D" parent="Atmosphere"]',
        f'position = Vector3({shaft_g[0] - 2.0:.2f}, {shaft_g[1] - 7.5:.2f}, {shaft_g[2] - 2.0:.2f})',
        'light_color = Color(0.76, 0.91, 1.0, 1.0)',
        'light_energy = 2.6',
        'omni_range = 36.0',
        'omni_attenuation = 1.4',
        '',
        '[node name="IceCave_Warm_HearthLight" type="OmniLight3D" parent="Atmosphere"]',
        f'position = Vector3({fire_g[0]:.2f}, {fire_g[1] + 1.3:.2f}, {fire_g[2]:.2f})',
        'light_color = Color(1.0, 0.52, 0.16, 1.0)',
        'light_energy = 6.2',
        'omni_range = 28.0',
        'omni_attenuation = 1.35',
        '',
        '[node name="Snowfall_Corridor" type="CPUParticles3D" parent="Atmosphere"]',
        f'position = Vector3({p2_g[0]:.2f}, {p2_g[1] + 12.0:.2f}, {p2_g[2]:.2f})',
        'amount = 220',
        'lifetime = 6.5',
        'preprocess = 4.0',
        'extra_cull_margin = 160.0',
        'mesh = SubResource("Mesh_SnowFlake")',
        'emission_shape = 3',
        'emission_box_extents = Vector3(36.0, 8.0, 48.0)',
        'direction = Vector3(0.18, -1.0, 0.22)',
        'spread = 22.0',
        'gravity = Vector3(0.4, -0.8, 0.5)',
        'initial_velocity_min = 2.2',
        'initial_velocity_max = 4.0',
        'scale_amount_min = 0.7',
        'scale_amount_max = 1.6',
        '',
        '[node name="Snowfall_Basin" type="CPUParticles3D" parent="Atmosphere"]',
        f'position = Vector3({p4_g[0]:.2f}, {p4_g[1] + 14.0:.2f}, {p4_g[2]:.2f})',
        'amount = 260',
        'lifetime = 7.0',
        'preprocess = 4.0',
        'extra_cull_margin = 160.0',
        'mesh = SubResource("Mesh_SnowFlake")',
        'emission_shape = 3',
        'emission_box_extents = Vector3(44.0, 10.0, 44.0)',
        'direction = Vector3(0.15, -1.0, 0.18)',
        'spread = 25.0',
        'gravity = Vector3(0.35, -0.75, 0.4)',
        'initial_velocity_min = 2.0',
        'initial_velocity_max = 3.8',
        'scale_amount_min = 0.75',
        'scale_amount_max = 1.65',
        '',
    ]

    with open(TSCN_OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"ZONE 1 SCENE WRITTEN ({len(items)} modular kit instances) -> {TSCN_OUT}")


def render_zone1_first_person_previews(items):
    """Assemble base_terrain + backdrop + Zone 1 kit instances in Blender to render 1P verification shots!"""
    import bpy
    from mathutils import Vector, Euler, Matrix

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    # Import base_terrain.glb & backdrop_mountains.glb
    for glb_name in ("base_terrain.glb", "backdrop_mountains.glb"):
        p = os.path.join(PROJECT_ROOT, "demo_godot", "assets", glb_name)
        if os.path.exists(p):
            bpy.ops.import_scene.gltf(filepath=p)

    # Load each kit visual mesh once from kit_ice_glacier.blend & primal_props.blend
    kit_blend = os.path.join(PROJECT_ROOT, "blender", "kit_ice_glacier.blend")
    props_blend = os.path.join(PROJECT_ROOT, "blender", "primal_props.blend")
    mesh_name_map = {
        "wall_overhang": "IceWallOverhang",
        "wall_sheer":    "IceWallSheer",
        "arch_gate":     "IceArchGate",
        "pillar":        "IcePillarSpire",
        "boulder":       "IceBoulderCluster",
        "cave":          "IceCavePortal",
        "stag":          "HeroStagRemains",
        "snow_pine":     "HeroWindbentSnowPine",
        "campfire":      "POI_Campfire",
        "sleeping_mat":  "Prop_Sleeping_Mat",
    }
    loaded_meshes = {}
    for bpath in (kit_blend, props_blend):
        if not os.path.exists(bpath):
            continue
        with bpy.data.libraries.load(bpath, link=False) as (data_from, data_to):
            wanted = list(mesh_name_map.values())
            data_to.meshes = [m for m in wanted if m in data_from.meshes and m not in loaded_meshes]
        for m in data_to.meshes:
            if m is not None:
                loaded_meshes[m.name] = m

    col_z1 = bpy.data.collections.new("Zone1_Preview")
    scene.collection.children.link(col_z1)

    # Convert Godot transform (px, py, pz) + Godot YXZ Euler (rx, ry, rz) -> Blender Z-up transform!
    # Godot (gx, gy, gz) <-> Blender (bx = gx, by = -gz, bz = gy)
    # Wait: base_terrain.glb imported back via glTF is ALREADY converted by Blender back to Blender Z-up!
    # So we convert each item's Godot YXZ rotation into Blender Z-up matrix via change-of-basis C!
    C_g2b = Matrix((
        (1.0,  0.0,  0.0),
        (0.0,  0.0, -1.0),
        (0.0,  1.0,  0.0),
    ))
    C_b2g = C_g2b.transposed()

    for it in items:
        mname = mesh_name_map[it["kit"]]
        mesh = loaded_meshes.get(mname)
        if mesh is None:
            continue
        gx, gy, gz = it["pos"]
        rx, ry, rz = it["rot"]
        sx, sy, sz = it["scale"]
        # Build Godot YXZ rotation matrix: R_g = Ry(ry) @ Rx(rx) @ Rz(rz)
        R_g = Matrix.Rotation(ry, 3, 'Y') @ Matrix.Rotation(rx, 3, 'X') @ Matrix.Rotation(rz, 3, 'Z')
        # Scale in Godot local (sx, sy, sz) -> Blender local (sx, sz, sy)
        R_b = C_g2b @ R_g @ C_b2g

        obj = bpy.data.objects.new(it["name"], mesh)
        col_z1.objects.link(obj)
        obj.location = (gx, -gz, gy)
        obj.rotation_euler = R_b.to_euler('XYZ')
        obj.scale = (sx, sz, sy)

    # Cold icy daylight + subtle mist world matching Zone 1 atmosphere!
    sun_d = bpy.data.lights.new("Sun_Glacier", type='SUN')
    sun_d.energy = 3.6
    sun_d.color = (0.86, 0.94, 1.0)
    sun_o = bpy.data.objects.new("Sun_Glacier", sun_d)
    scene.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(46.0), math.radians(16.0), math.radians(-38.0)), 'XYZ')

    # Warm hearth light inside Glacier Cave
    p4x, p4y, _, _ = gmap.GLACIER_CANYON_SPINE[4]
    p5x, p5y, _, _ = gmap.GLACIER_CANYON_SPINE[5]
    dl = max(math.hypot(p4x - p5x, p4y - p5y), 1e-6)
    in_x, in_y = -(p4x - p5x) / dl, -(p4y - p5y) / dl
    fx, fy = p5x + in_x * 2.5, p5y + in_y * 2.5
    fz = gmap.get_height(fx, fy) + 1.8
    pl_d = bpy.data.lights.new("Cave_Fire", type='POINT')
    pl_d.energy = 3500.0
    pl_d.color = (1.0, 0.48, 0.14)
    pl_o = bpy.data.objects.new("Cave_Fire", pl_d)
    pl_o.location = (fx, fy, fz)
    scene.collection.objects.link(pl_o)

    world = bpy.data.worlds.new("Glacier_Mist")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.72, 0.85, 0.95, 1.0)
        bg.inputs["Strength"].default_value = 0.95

    cam_d = bpy.data.cameras.new("Cam_1P")
    cam_d.lens = 24.0
    cam_d.clip_end = 3500.0
    cam_o = bpy.data.objects.new("Cam_1P", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720

    def shoot_1p(bx, by, tx, ty, eye_h, target_h, out_path):
        cz = gmap.get_height(bx, by) + eye_h
        tz = gmap.get_height(tx, ty) + target_h
        cam_o.location = Vector((bx, by, cz))
        cam_o.rotation_euler = (Vector((tx, ty, tz)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = out_path
        bpy.ops.render.render(write_still=True)

    # Shot 1: Standing at approach P0 looking directly into the Glacier Arch Chokepoint!
    shoot_1p(25.0, 236.0, 6.0, 286.0, 2.0, 7.5, RENDER_GATE)
    # Shot 2: Inside the overhanging Cathedral Corridor looking through sky-slit toward Stag Remains & Ice Cave!
    shoot_1p(-42.0, 336.0, -96.0, 384.0, 2.0, 4.2, RENDER_VISTA)
    # Shot 3: Hero Amphitheater Vista — Giant Stag Skull & Antlers framing the glowing Glacier Ice Cave!
    render_basin = os.path.join(PROJECT_ROOT, "renders", "preview_zone1_basin.png")
    shoot_1p(-64.0, 355.0, -104.0, 390.0, 2.1, 3.6, render_basin)
    print(f"ZONE 1 1P PREVIEWS RENDERED -> {RENDER_GATE}, {RENDER_VISTA}, {render_basin}")


if __name__ == "__main__":
    items = build_layout()
    write_godot_tscn(items)
    if "--render" in sys.argv:
        render_zone1_first_person_previews(items)
