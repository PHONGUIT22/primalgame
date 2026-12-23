import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — PREHISTORIC CAVEMAN CHARACTER + STONE KNIFE + STONE SPEAR
# Matched to user's concept sketch & Oros PS1 art style:
#   - Wild spiky lion-mane hair, angry brows, fierce grimacing mouth, scruffy beard
#   - Diagonal one-shoulder fur/pelt tunic (bare opposite shoulder & chest)
#   - Simple rounded ball hands (no fingers) & chunky simple feet (no toes)
#   - Full Godot-ready Humanoid Armature Rig (A-pose, bottom-center at Z = 0)
#   - Weapon 1: Stone Knife knapped from a river cobble (handle + sharp stone blade)
#   - Weapon 2: Stone Spear crafted from a crooked branch + knapped cobble spearhead
#               + braided green-olive grass/plant fiber lashing at the joint
#   - Authentic PS1 64x64 Closest-filtered pixel textures + Gouraud vertex shading
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
BLEND_OUT = os.path.join(BASE_DIR, "blender", "primal_player_weapons.blend")
CHAR_EXPORT_DIR = os.path.join(BASE_DIR, "exports", "characters")
WEAP_EXPORT_DIR = os.path.join(BASE_DIR, "exports", "weapons")
RENDER_DIR = os.path.join(BASE_DIR, "renders")

for d in (os.path.dirname(BLEND_OUT), CHAR_EXPORT_DIR, WEAP_EXPORT_DIR, RENDER_DIR):
    os.makedirs(d, exist_ok=True)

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


def quantize_ps1(c, x, y, levels=14):
    d = (BAYER_4X4[y & 3][x & 3] / 16.0 - 0.5) / levels
    return clamp01(round((c + d) * levels) / levels)


def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


# ==============================================================================
# PS1 64x64 CLOSEST PIXEL TEXTURE & MATERIAL ENGINE
# ==============================================================================

def make_ps1_image(name, base_rgb, dark_rgb, light_rgb, pattern="grain", size=64, seed=1):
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
            hi = rng.uniform(-0.10, 0.10)

            if pattern == "skin":
                # Subtle sun-tanned dusty prehistoric skin grain
                t = clamp01(0.50 + (cn - 0.5) * 0.36 + hi * 0.7)
            elif pattern == "hair":
                # Coarse tangled dark hair strands
                strand = math.sin(u * math.pi * 18.0 + cn * 4.0) * 0.28
                t = clamp01(0.46 + strand + (cn - 0.5) * 0.40 + hi)
            elif pattern == "pelt":
                # Spotted/mottled wild beast fur pelt (classic caveman hide!)
                spot = math.sin(u * math.pi * 6.0 + cn * 2.5) * math.cos(v * math.pi * 6.0 - cn * 2.5)
                if spot > 0.42:
                    t = clamp01(0.14 + hi * 0.5)  # Dark beast pelt spot
                else:
                    t = clamp01(0.56 + (cn - 0.5) * 0.45 + hi)
            elif pattern == "cobble":
                # Smooth river cobble stone with subtle speckled mineral grain
                speck = 0.25 if rng.random() < 0.08 else (-0.22 if rng.random() < 0.08 else 0.0)
                t = clamp01(0.48 + (cn - 0.5) * 0.52 + speck + hi)
            elif pattern == "flint_edge":
                # Sharp chipped/knapped flint facets (high-contrast conchoidal ridges)
                ridge = math.sin((u * 10.0 + v * 14.0) * math.pi + cn * 3.5) * 0.32
                t = clamp01(0.58 + ridge + (cn - 0.5) * 0.45 + hi)
            elif pattern == "bark":
                streak = math.sin(u * math.pi * 16.0 + cn * 3.0) * 0.32
                t = clamp01(0.50 + streak + (cn - 0.5) * 0.45 + hi)
            elif pattern == "grass_cord":
                # Twisted braided grass/vine cordage fibers
                braid = math.sin((u * 14.0 + v * 14.0) * math.pi) * 0.30
                t = clamp01(0.50 + braid + (cn - 0.5) * 0.38 + hi)
            else:
                t = clamp01(0.50 + (cn - 0.5) * 0.50 + hi)

            if t < 0.5:
                k = t * 2.0
                r = dark_rgb[0] * (1 - k) + base_rgb[0] * k
                g = dark_rgb[1] * (1 - k) + base_rgb[1] * k
                b = dark_rgb[2] * (1 - k) + base_rgb[2] * k
            else:
                k = (t - 0.5) * 2.0
                r = base_rgb[0] * (1 - k) + light_rgb[0] * k
                g = base_rgb[1] * (1 - k) + light_rgb[1] * k
                b = base_rgb[2] * (1 - k) + light_rgb[2] * k

            idx = (y * size + x) * 4
            pixels[idx]     = quantize_ps1(r, x, y)
            pixels[idx + 1] = quantize_ps1(g, x, y)
            pixels[idx + 2] = quantize_ps1(b, x, y)
            pixels[idx + 3] = 1.0

    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_ps1_mat(name, base_rgb, dark_rgb=None, light_rgb=None, pattern="grain",
                 seed=1, roughness=0.92, specular=0.04, use_vcol=True):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    if dark_rgb is None:
        dark_rgb = tuple(c * 0.58 for c in base_rgb)
    if light_rgb is None:
        light_rgb = tuple(min(1.0, c * 1.32 + 0.03) for c in base_rgb)

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_ps1_image(f"Tex_{name}", base_rgb, dark_rgb, light_rgb, pattern=pattern, size=64, seed=seed)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Closest'
    tex.location = (-540, 240)

    if use_vcol:
        vcol = nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        vcol.location = (-540, 20)
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = 1.0
        mix.location = (-260, 160)
        links.new(tex.outputs["Color"], mix.inputs["A"])
        links.new(vcol.outputs["Color"], mix.inputs["B"])
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


def finalize_ps1_mesh(name, bm, mats, col, uv_density=1.8, ao_min=0.72, ao_max=1.06):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")

    zs = [v.co.z for v in bm.verts]
    z_min, z_max = min(zs), max(zs)
    z_span = max(0.05, z_max - z_min)

    for f in bm.faces:
        f.normal_update()
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        up = clamp01(n.z * 0.5 + 0.5)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_density, co.y * uv_density
            elif ax >= ay:
                u, v = co.y * uv_density, co.z * uv_density
            else:
                u, v = co.x * uv_density, co.z * uv_density
            loop[uv_layer].uv = (u, v)

            ht = clamp01((co.z - z_min) / z_span)
            shade = ao_min + (ao_max - ao_min) * (ht * 0.55 + up * 0.45)
            loop[col_layer] = (clamp01(shade * 1.02), clamp01(shade), clamp01(shade * 0.96), 1.0)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    for p in mesh.polygons:
        p.use_smooth = False

    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    for m in mats:
        obj.data.materials.append(m)
    return obj


# ==============================================================================
# LOW-POLY GEOMETRY BUILDER PRIMITIVES
# ==============================================================================

def add_tube(bm, p0, p1, r0, r1, segs=7, scale_xy=(1.0, 1.0), mat_idx=0, cap_ends=True):
    v0, v1 = Vector(p0), Vector(p1)
    axis = v1 - v0
    if axis.length < 1e-5:
        return
    z_dir = axis.normalized()
    ref = Vector((1, 0, 0)) if abs(z_dir.x) < 0.9 else Vector((0, 1, 0))
    y_dir = z_dir.cross(ref).normalized()
    x_dir = y_dir.cross(z_dir).normalized()

    sx, sy = scale_xy
    ring0, ring1 = [], []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a) * sx, math.sin(a) * sy
        ring0.append(bm.verts.new(v0 + (x_dir * ca + y_dir * sa) * r0))
        ring1.append(bm.verts.new(v1 + (x_dir * ca + y_dir * sa) * r1))

    for i in range(segs):
        ni = (i + 1) % segs
        f = bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
        f.material_index = mat_idx

    if cap_ends:
        if r0 > 1e-4:
            f0 = bm.faces.new(list(reversed(ring0)))
            f0.material_index = mat_idx
        if r1 > 1e-4:
            f1 = bm.faces.new(ring1)
            f1.material_index = mat_idx


def add_chain_tube(bm, pts, radii, segs=7, scale_xy=(1.0, 1.0), mat_idx=0, cap_ends=True):
    """Multi-segment organic low-poly tube (great for crooked branches, arms, legs, hair spikes!)."""
    rings = []
    n = len(pts)
    sx, sy = scale_xy
    for i in range(n):
        p = Vector(pts[i])
        r = radii[i]
        if i == 0:
            t = (Vector(pts[1]) - p).normalized()
        elif i == n - 1:
            t = (p - Vector(pts[i - 1])).normalized()
        else:
            t = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
        ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
        y_dir = t.cross(ref).normalized()
        x_dir = y_dir.cross(t).normalized()
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            ring.append(bm.verts.new(p + (x_dir * (math.cos(a) * sx) + y_dir * (math.sin(a) * sy)) * r))
        rings.append(ring)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = mat_idx

    if cap_ends:
        f0 = bm.faces.new(list(reversed(rings[0])))
        f0.material_index = mat_idx
        f1 = bm.faces.new(rings[-1])
        f1.material_index = mat_idx


def add_ico(bm, center, scale_xyz, rot_deg=(0, 0, 0), subdiv=1, jitter=0.0, seed=0, mat_idx=0):
    rng = random.Random(seed)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    verts = ret["verts"]
    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    for v in verts:
        jx = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
        jy = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
        jz = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
        p = Vector((v.co.x * scale_xyz[0] * jx, v.co.y * scale_xyz[1] * jy, v.co.z * scale_xyz[2] * jz))
        v.co = rot_m @ p + c
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx


def add_box(bm, center, half_xyz, rot_deg=(0, 0, 0), mat_idx=0):
    ret = bmesh.ops.create_cube(bm, size=2.0)
    verts = ret["verts"]
    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    for v in verts:
        p = Vector((v.co.x * half_xyz[0], v.co.y * half_xyz[1], v.co.z * half_xyz[2]))
        v.co = rot_m @ p + c
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx


def add_knapped_stone_blade(bm, base_z, tip_z, max_half_w, max_half_t,
                            shoulder_frac=0.22, seed=42, mat_core=0, mat_edge=1):
    """
    Build a chunky, sharp knapped river-cobble stone blade (diamond cross-section
    with asymmetric chipped flint bevels and slight organic irregularity).
    Blade lies in X (width) x Y (thickness) along +Z from base_z to tip_z.
    """
    rng = random.Random(seed)
    length = tip_z - base_z
    # Longitudinal profile slices: (t_along_z, width_mult, thick_mult)
    profile = [
        (0.00, 0.42, 0.72),  # Base tang junction
        (0.10, 0.72, 0.88),  # Expanding toward shoulders
        (shoulder_frac, 1.00, 1.00),  # Broadest barbed shoulders (matches sketch!)
        (0.42, 0.88, 0.86),
        (0.64, 0.64, 0.66),
        (0.84, 0.34, 0.42),
    ]
    rings = []
    for idx, (tz, wm, tm) in enumerate(profile):
        z = base_z + tz * length
        hw = max_half_w * wm * rng.uniform(0.94, 1.06)
        ht = max_half_t * tm * rng.uniform(0.92, 1.08)
        # 6-vertex diamond-hex cross-section: sharp left/right cutting edges + chunky central spine!
        ring = [
            bm.verts.new((-hw,        rng.uniform(-0.004, 0.004), z + rng.uniform(-0.005, 0.005))),  # 0: Left cutting edge
            bm.verts.new((-hw * 0.42, -ht,                        z)),                               # 1: Front-left bevel
            bm.verts.new(( hw * 0.42, -ht,                        z)),                               # 2: Front-right bevel
            bm.verts.new(( hw,        rng.uniform(-0.004, 0.004), z + rng.uniform(-0.005, 0.005))),  # 3: Right cutting edge
            bm.verts.new(( hw * 0.42,  ht,                        z)),                               # 4: Back-right bevel
            bm.verts.new((-hw * 0.42,  ht,                        z)),                               # 5: Back-left bevel
        ]
        rings.append(ring)

    tip_v = bm.verts.new((rng.uniform(-0.004, 0.004), 0.0, tip_z))

    # Connect longitudinal blade faces (outer bevel faces get lighter chipped flint mat_edge!)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(6):
            sn = (s + 1) % 6
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            # Edges bordering sharp left (0) and right (3) cutting edges get chipped flint material!
            f.material_index = mat_edge if s in (0, 2, 3, 5) else mat_core

    # Sharp spear/knife point
    top_r = rings[-1]
    for s in range(6):
        sn = (s + 1) % 6
        f = bm.faces.new((top_r[s], top_r[sn], tip_v))
        f.material_index = mat_edge

    # Bottom cap
    f_bot = bm.faces.new(list(reversed(rings[0])))
    f_bot.material_index = mat_core


# ==============================================================================
# 1. WEAPON: STONE KNIFE (DAO ĐÁ — CHẾ TỪ HÒN ĐÁ CUỘI!)
#    Origin (0, 0, 0) at grip center, blade pointing +Z (~0.40m total length)
# ==============================================================================

def build_stone_knife(col):
    m_cobble = make_ps1_mat("PS1_Stone_Cobble", (0.34, 0.32, 0.30), (0.16, 0.15, 0.14), (0.50, 0.48, 0.44), pattern="cobble", seed=401)
    m_flint  = make_ps1_mat("PS1_Stone_Chipped",(0.54, 0.52, 0.48), (0.30, 0.29, 0.27), (0.76, 0.74, 0.68), pattern="flint_edge", seed=402)
    m_grip   = make_ps1_mat("PS1_Cobble_Grip",  (0.26, 0.24, 0.22), (0.12, 0.11, 0.10), (0.38, 0.36, 0.33), pattern="cobble", seed=403)

    bm = bmesh.new()
    # Chunky river-cobble stone handle / tang (rounded butt at z = -0.10, meets blade base at z = +0.06)
    add_chain_tube(
        bm,
        [(0.0, 0.0, -0.10), (0.003, 0.0, -0.02), (0.0, 0.0, 0.065)],
        [0.028, 0.024, 0.030],
        segs=6, scale_xy=(1.25, 0.85), mat_idx=2, cap_ends=True
    )
    # Rounded cobble pommel cap (shows it's chipped from a smooth river pebble!)
    add_ico(bm, (0.0, 0.0, -0.105), (0.036, 0.024, 0.028), subdiv=1, jitter=0.14, seed=410, mat_idx=2)

    # Broad sharp triangular knapped-stone blade (matches the right-side knife silhouette in sketch!)
    add_knapped_stone_blade(
        bm, base_z=0.055, tip_z=0.32, max_half_w=0.072, max_half_t=0.022,
        shoulder_frac=0.20, seed=415, mat_core=0, mat_edge=1
    )

    return finalize_ps1_mesh("Weapon_Stone_Knife", bm, [m_cobble, m_flint, m_grip], col, uv_density=4.2, ao_min=0.76, ao_max=1.08)


# ==============================================================================
# 2. WEAPON: STONE SPEAR (LAO ĐÁ — CÀNH CÂY + ĐÁ CUỘI + DÂY CỎ NỐI!)
#    Origin (0, 0, 0) at hand grip (~mid-shaft), spearhead pointing +Z (~2.15m total)
# ==============================================================================

def build_stone_spear(col):
    m_branch = make_ps1_mat("PS1_Spear_Branch", (0.28, 0.17, 0.095),(0.12, 0.07, 0.04), (0.44, 0.28, 0.15), pattern="bark", seed=501)
    m_cobble = make_ps1_mat("PS1_Stone_Cobble", (0.34, 0.32, 0.30), (0.16, 0.15, 0.14), (0.50, 0.48, 0.44), pattern="cobble", seed=401)
    m_flint  = make_ps1_mat("PS1_Stone_Chipped",(0.54, 0.52, 0.48), (0.30, 0.29, 0.27), (0.76, 0.74, 0.68), pattern="flint_edge", seed=402)
    m_grass  = make_ps1_mat("PS1_Grass_Lashing",(0.30, 0.38, 0.14), (0.14, 0.20, 0.06), (0.48, 0.56, 0.22), pattern="grass_cord", seed=502)

    bm = bmesh.new()

    # 1. Natural crooked wooden branch shaft (from z = -0.95 butt to z = +0.86 split socket)
    shaft_pts = [
        ( 0.000,  0.000, -0.95),
        ( 0.012, -0.006, -0.50),
        ( 0.000,  0.000,  0.00),  # Hand grip right at origin (0,0,0)!
        (-0.010,  0.008,  0.42),
        ( 0.004, -0.004,  0.74),
        ( 0.000,  0.000,  0.88),
    ]
    shaft_r = [0.018, 0.022, 0.023, 0.024, 0.026, 0.029]
    add_chain_tube(bm, shaft_pts, shaft_r, segs=6, mat_idx=0, cap_ends=True)

    # Small trimmed branch knots / twig stubs along the shaft (clearly a real tree branch!)
    add_tube(bm, (0.010, -0.005, -0.44), (0.048, -0.022, -0.37), 0.012, 0.005, segs=4, mat_idx=0)
    add_tube(bm, (-0.009, 0.007,  0.34), (-0.042, 0.020,  0.41), 0.011, 0.005, segs=4, mat_idx=0)

    # Split wooden prongs clamping the base of the stone spearhead
    add_tube(bm, (0.0, -0.014, 0.78), (0.0, -0.022, 0.94), 0.015, 0.009, segs=5, mat_idx=0)
    add_tube(bm, (0.0,  0.014, 0.78), (0.0,  0.022, 0.94), 0.015, 0.009, segs=5, mat_idx=0)

    # 2. Knapped river-cobble spearhead (broad triangular leaf blade, z = 0.84 -> 1.24)
    add_knapped_stone_blade(
        bm, base_z=0.84, tip_z=1.24, max_half_w=0.078, max_half_t=0.024,
        shoulder_frac=0.22, seed=512, mat_core=1, mat_edge=2
    )

    # 3. Braided green-olive grass/plant fiber lashing tightly binding stone to branch!
    # 6 tilted crisscrossed coil bands wrapping the socket (z = 0.74 to 0.92)
    coil_specs = [
        (0.755, 0.036,  10,  4),
        (0.785, 0.038,  -8,  6),
        (0.815, 0.040,  12, -5),
        (0.845, 0.042, -10,  4),
        (0.875, 0.043,   9, -6),
        (0.905, 0.041, -12,  5),
    ]
    for zc, rc, rx, ry in coil_specs:
        add_ico(bm, (0.0, 0.0, zc), (rc * 1.18, rc * 0.96, 0.016), rot_deg=(rx, ry, 0), subdiv=1, jitter=0.08, seed=int(zc * 1000), mat_idx=3)

    # Diagonal X-cross grass straps over the lower shoulders of the stone blade
    for side in (-1.0, 1.0):
        add_tube(bm, (side * 0.034, -0.022, 0.81), (-side * 0.042, -0.024, 0.94), 0.010, 0.008, segs=4, mat_idx=3)
        add_tube(bm, (side * 0.034,  0.022, 0.81), (-side * 0.042,  0.024, 0.94), 0.010, 0.008, segs=4, mat_idx=3)

    # Loose dangling grass-blade knot tails sticking out of the binding (unmistakably plant fibers!)
    grass_tails = [
        [(0.036, -0.018, 0.82), (0.082, -0.034, 0.79), (0.115, -0.045, 0.73)],
        [(-0.038, 0.016, 0.85), (-0.085, 0.030, 0.83), (-0.118, 0.042, 0.77)],
        [(0.028,  0.028, 0.88), (0.068,  0.052, 0.91), (0.095,  0.068, 0.87)],
    ]
    for pts in grass_tails:
        add_chain_tube(bm, pts, [0.009, 0.006, 0.002], segs=4, mat_idx=3, cap_ends=True)

    return finalize_ps1_mesh("Weapon_Stone_Spear", bm, [m_branch, m_cobble, m_flint, m_grass], col, uv_density=3.2, ao_min=0.74, ao_max=1.08)


# ==============================================================================
# 3. CHARACTER: PREHISTORIC CAVEMAN (NHÂN VẬT NGUYÊN THỦY — MATCHING SKETCH!)
#    Height: ~1.78m, A-pose, facing -Y, bottom-center at Z = 0.0
#    Wild spiky hair, angry brows, fierce mouth, scruffy beard, one-shoulder
#    diagonal fur tunic (bare opposite shoulder/chest), rounded ball hands
#    (NO fingers!), simple chunky feet (NO toes!), rigged for Godot!
# ==============================================================================

def build_caveman_character(col):
    m_skin   = make_ps1_mat("PS1_Caveman_Skin",  (0.56, 0.36, 0.24), (0.32, 0.19, 0.12), (0.72, 0.50, 0.35), pattern="skin", seed=601)
    m_hair   = make_ps1_mat("PS1_Caveman_Hair",  (0.11, 0.075, 0.05),(0.04, 0.025, 0.018),(0.20, 0.13, 0.085), pattern="hair", seed=602)
    m_pelt   = make_ps1_mat("PS1_Caveman_Pelt",  (0.46, 0.25, 0.10), (0.15, 0.07, 0.03), (0.64, 0.39, 0.17), pattern="pelt", seed=603)
    m_trim   = make_ps1_mat("PS1_Caveman_Trim",  (0.22, 0.12, 0.06), (0.09, 0.05, 0.025),(0.34, 0.20, 0.10), pattern="bark", seed=604)
    m_eye    = make_ps1_mat("PS1_Caveman_Eye",   (0.015, 0.012, 0.012),(0.01,0.01,0.01), (0.04, 0.035, 0.035), roughness=0.35, specular=0.30, use_vcol=False)
    m_teeth  = make_ps1_mat("PS1_Caveman_Teeth", (0.86, 0.82, 0.72), (0.62, 0.58, 0.50), (0.95, 0.92, 0.86), roughness=0.55, use_vcol=False)
    m_mouth  = make_ps1_mat("PS1_Caveman_Mouth", (0.14, 0.03, 0.025),(0.06, 0.01, 0.01), (0.24, 0.06, 0.05), roughness=0.85, use_vcol=False)
    m_nip    = make_ps1_mat("PS1_Skin_Detail",   (0.28, 0.14, 0.09), (0.16, 0.08, 0.05), (0.38, 0.20, 0.13), pattern="skin", seed=605)

    # Material indices:
    # 0=skin, 1=hair, 2=pelt, 3=trim/belt/wraps, 4=eye, 5=teeth, 6=mouth, 7=skin_detail
    bm = bmesh.new()

    # ==========================================================================
    # A. TORSO & DIAGONAL ONE-SHOULDER FUR TUNIC (matches sketch!)
    #    Facing -Y: character's RIGHT is -X (left side of viewer), LEFT is +X (right side of viewer)
    # ==========================================================================
    # Bare sturdy caveman chest/torso underneath (visible on character's left chest +X!)
    torso_pts = [
        (0.0, 0.0, 0.84),  # Pelvis/hips
        (0.0, 0.0, 1.04),  # Waist
        (0.0, 0.0, 1.24),  # Mid chest
        (0.0, 0.0, 1.40),  # Upper shoulders
    ]
    torso_r = [0.165, 0.155, 0.190, 0.185]
    add_chain_tube(bm, torso_pts, torso_r, segs=8, scale_xy=(1.18, 0.74), mat_idx=0, cap_ends=True)

    # Broad muscular bare shoulder caps
    add_ico(bm, (-0.23, 0.0, 1.35), (0.095, 0.090, 0.095), subdiv=1, mat_idx=0)
    add_ico(bm, ( 0.23, 0.0, 1.35), (0.095, 0.090, 0.095), subdiv=1, mat_idx=0)
    # Small chest pec detail on the bare left chest (classic sketch detail!)
    add_ico(bm, (0.095, -0.138, 1.27), (0.014, 0.008, 0.014), subdiv=0, mat_idx=7)

    # --- ONE-SHOULDER DIAGONAL CAVEMAN FUR TUNIC (draped over RIGHT shoulder -X -> LEFT hip +X!) ---
    # Skirt / lower tunic wrapping hips & upper thighs (ragged jagged bottom edge!)
    segs_t = 10
    rng_t = random.Random(620)
    ring_bot, ring_mid, ring_top = [], [], []
    for i in range(segs_t):
        ang = 2.0 * math.pi * i / segs_t
        ca, sa = math.cos(ang), math.sin(ang)
        # Ragged sawtooth hem around bottom of pelt skirt (z ~ 0.66 - 0.74)
        z_hem = 0.70 + (0.045 if i % 2 == 0 else -0.040) + rng_t.uniform(-0.01, 0.01)
        # Diagonal neckline! High on right shoulder (-X, ca < 0 -> z=1.43), low under left armpit (+X, ca > 0 -> z=1.06)!
        diag_t = clamp01((-ca + 1.0) * 0.5)  # 1.0 on right (-X), 0.0 on left (+X)
        z_top = 1.06 + diag_t * 0.37 + (0.025 if i % 2 == 0 else -0.015)

        rx_b, ry_b = 0.255, 0.175
        rx_m, ry_m = 0.205, 0.145
        rx_t, ry_t = 0.228, 0.155
        ring_bot.append(bm.verts.new((ca * rx_b, sa * ry_b, z_hem)))
        ring_mid.append(bm.verts.new((ca * rx_m, sa * ry_m, 0.98)))
        ring_top.append(bm.verts.new((ca * rx_t, sa * ry_t, z_top)))

    for i in range(segs_t):
        ni = (i + 1) % segs_t
        f1 = bm.faces.new((ring_bot[i], ring_bot[ni], ring_mid[ni], ring_mid[i]))
        f1.material_index = 2
        f2 = bm.faces.new((ring_mid[i], ring_mid[ni], ring_top[ni], ring_top[i]))
        f2.material_index = 2

    # Smooth diagonal fur shoulder strap bridging seamlessly across right shoulder (-X)
    add_chain_tube(
        bm,
        [(-0.13, -0.13, 1.28), (-0.17, -0.02, 1.41), (-0.15, 0.10, 1.37), (-0.11, 0.13, 1.24)],
        [0.055, 0.058, 0.056, 0.052], segs=6, scale_xy=(1.25, 0.58), mat_idx=2, cap_ends=True
    )
    # Waist hide belt / leather cord cinching the tunic
    add_tube(bm, (0, 0, 0.94), (0, 0, 1.01), 0.215, 0.210, segs=10, scale_xy=(1.02, 0.72), mat_idx=3, cap_ends=False)
    # Small hide armband/wrap on left upper arm (as drawn on right side of character in sketch!)
    add_tube(bm, (0.31, 0.0, 1.27), (0.37, 0.0, 1.18), 0.076, 0.070, segs=6, mat_idx=2, cap_ends=True)

    # ==========================================================================
    # B. NECK, HEAD, FIERCE FACE (ANGRY BROWS, CHUNKY NOSE, BARED TEETH, BEARD)
    #    & HUGE WILD SPIKY CAVEMAN HAIR MANE!
    # ==========================================================================
    # Thick neck
    add_tube(bm, (0, 0, 1.38), (0, -0.01, 1.50), 0.088, 0.078, segs=7, mat_idx=0)

    # Chunky blocky-low-poly caveman head (strong jaw & brow!)
    add_ico(bm, (0.0, -0.02, 1.63), (0.135, 0.140, 0.155), subdiv=1, jitter=0.04, seed=630, mat_idx=0)
    # Heavy protruding Neanderthal brow ridge
    add_box(bm, (0.0, -0.135, 1.69), (0.095, 0.032, 0.024), rot_deg=(8, 0, 0), mat_idx=0)

    # Chunky broad caveman nose (matches sketch!)
    add_box(bm, (0.0, -0.155, 1.625), (0.026, 0.028, 0.032), rot_deg=(-12, 0, 0), mat_idx=0)
    add_ico(bm, (0.0, -0.168, 1.602), (0.032, 0.020, 0.016), subdiv=0, mat_idx=0)

    # Angry slanted bushy eyebrows (V-angled inward like the sketch!)
    for side in (-1.0, 1.0):
        add_box(
            bm,
            (side * 0.055, -0.150, 1.682),
            (0.044, 0.018, 0.014),
            rot_deg=(0, side * 22.0, side * -12.0),
            mat_idx=1
        )
        # Sharp dark glossy eyes tucked right under angry brows
        add_ico(bm, (side * 0.052, -0.145, 1.652), (0.022, 0.014, 0.018), subdiv=1, mat_idx=4)

    # Fierce open grimacing mouth with bared white teeth (just like the sketch!)
    add_box(bm, (0.0, -0.142, 1.558), (0.062, 0.018, 0.026), mat_idx=6)  # Dark mouth interior
    add_box(bm, (0.0, -0.148, 1.564), (0.052, 0.014, 0.014), mat_idx=5)  # Fierce white teeth bar!

    # Scruffy jagged beard wrapping chin & jawline symmetrically (clean cheeks below eyes!)
    beard_specs = [
        (( 0.00, -0.128, 1.495), (0.076, 0.044, 0.040), (10, 0, 0), 641),
        ((-0.072,-0.100, 1.515), (0.048, 0.044, 0.042), (0, -14, 16), 642),
        (( 0.072,-0.100, 1.515), (0.048, 0.044, 0.042), (0,  14,-16), 643),
        ((-0.108,-0.052, 1.548), (0.038, 0.042, 0.044), (0, -18, 22), 644),
        (( 0.108,-0.052, 1.548), (0.038, 0.042, 0.044), (0,  18,-22), 645),
    ]
    for pos, scl, rot, sd in beard_specs:
        add_ico(bm, pos, scl, rot_deg=rot, subdiv=1, jitter=0.14, seed=sd, mat_idx=1)

    # --- HUGE WILD SPIKY CAVEMAN HAIR MANE (THE SIGNATURE SILHOUETTE OF THE SKETCH!) ---
    # Thick messy hair cap covering top & back of skull (shifted slightly back so face stays clean!)
    add_ico(bm, (0.0, 0.055, 1.685), (0.180, 0.175, 0.170), subdiv=1, jitter=0.16, seed=650, mat_idx=1)
    add_ico(bm, (0.0, 0.105, 1.520), (0.210, 0.135, 0.190), subdiv=1, jitter=0.18, seed=651, mat_idx=1)

    # Dramatic wild spiky hair locks fanning out left, right, top & down to shoulders!
    rng_h = random.Random(660)
    # 1. Crown & top wild spikes
    top_spikes = [
        [( 0.00, -0.02, 1.78), ( 0.03,  0.02, 1.94), ( 0.08,  0.05, 2.04)],
        [(-0.08, -0.04, 1.76), (-0.14,  0.00, 1.90), (-0.18,  0.03, 1.99)],
        [( 0.09, -0.03, 1.76), ( 0.16,  0.01, 1.91), ( 0.22,  0.04, 1.98)],
        [( 0.00,  0.08, 1.76), (-0.02,  0.16, 1.90), (-0.04,  0.22, 1.96)],
    ]
    for pts in top_spikes:
        add_chain_tube(bm, pts, [0.065, 0.042, 0.008], segs=5, mat_idx=1)

    # 2. Big jagged side lion-mane locks cascading out & down past the shoulders (left & right!)
    for side in (-1.0, 1.0):
        side_locks = [
            # Upper wild outward flare
            [(side * 0.13,  0.00, 1.72), (side * 0.26,  0.02, 1.74), (side * 0.35,  0.04, 1.79)],
            # Mid-head big jagged flare
            [(side * 0.14,  0.02, 1.64), (side * 0.28,  0.04, 1.60), (side * 0.37,  0.06, 1.54)],
            # Lower cheek sweeping flare
            [(side * 0.14,  0.03, 1.55), (side * 0.27,  0.05, 1.46), (side * 0.34,  0.07, 1.37)],
            # Long shaggy locks hanging down over the shoulders/back
            [(side * 0.12,  0.07, 1.48), (side * 0.23,  0.10, 1.34), (side * 0.28,  0.12, 1.20)],
            [(side * 0.07,  0.11, 1.46), (side * 0.13,  0.15, 1.28), (side * 0.15,  0.17, 1.13)],
        ]
        for pts in side_locks:
            add_chain_tube(bm, pts, [0.072, 0.048, 0.008], segs=5, mat_idx=1)

    # Back center mane locks
    for ox in (-0.05, 0.05):
        add_chain_tube(
            bm,
            [(ox, 0.12, 1.54), (ox * 1.4, 0.18, 1.34), (ox * 1.6, 0.21, 1.15)],
            [0.075, 0.050, 0.010], segs=5, mat_idx=1
        )

    # ==========================================================================
    # C. ARMS (A-POSE) + SIMPLE ROUNDED BALL HANDS (NO FINGERS!)
    # ==========================================================================
    for side in (-1.0, 1.0):
        # Upper arm + elbow + forearm in clean A-pose (angled ~40 deg outward like sketch!)
        arm_pts = [
            (side * 0.22,  0.00, 1.35),  # Shoulder
            (side * 0.40,  0.02, 1.15),  # Elbow
            (side * 0.56, -0.03, 0.96),  # Wrist
        ]
        add_chain_tube(bm, arm_pts, [0.068, 0.056, 0.048], segs=6, mat_idx=0, cap_ends=True)
        # Simple leather wrist wrap
        add_tube(bm, (side * 0.52, -0.02, 1.00), (side * 0.56, -0.03, 0.96), 0.055, 0.052, segs=6, mat_idx=3)
        # ROUNDED BALL HAND — NO FINGERS (exact user request: "cái tay để hình tròn cx đc")!
        add_ico(bm, (side * 0.60, -0.04, 0.92), (0.066, 0.062, 0.064), subdiv=1, mat_idx=0)

    # ==========================================================================
    # D. STURDY LEGS + SIMPLE BLOCKY-ROUNDED FEET (NO TOES!)
    # ==========================================================================
    for side in (-1.0, 1.0):
        leg_pts = [
            (side * 0.13,  0.00, 0.84),  # Hip
            (side * 0.14, -0.02, 0.46),  # Knee
            (side * 0.14,  0.01, 0.08),  # Ankle
        ]
        add_chain_tube(bm, leg_pts, [0.082, 0.064, 0.052], segs=6, mat_idx=0, cap_ends=True)
        # Hide ankle wrap
        add_tube(bm, (side * 0.14, 0.01, 0.14), (side * 0.14, 0.01, 0.07), 0.058, 0.056, segs=6, mat_idx=3)
        # Simple chunky flat-bottomed caveman foot/hide moccasin (NO TOES!)
        add_ico(bm, (side * 0.14, -0.055, 0.048), (0.065, 0.120, 0.052), subdiv=1, mat_idx=3)

    # Clamp sole vertices cleanly at Z = 0.0 so character stands flush on the ground!
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0

    mats = [m_skin, m_hair, m_pelt, m_trim, m_eye, m_teeth, m_mouth, m_nip]
    mesh_obj = finalize_ps1_mesh("Player_Caveman", bm, mats, col, uv_density=2.2, ao_min=0.72, ao_max=1.06)

    # ==========================================================================
    # E. GODOT-READY HUMANOID ARMATURE RIG + WEAPON HAND SOCKET
    # ==========================================================================
    bones_spec = [
        ("Hips",        ( 0.00,  0.00, 0.86), ( 0.00,  0.00, 1.02), None),
        ("Spine",       ( 0.00,  0.00, 1.02), ( 0.00,  0.00, 1.22), "Hips"),
        ("Chest",       ( 0.00,  0.00, 1.22), ( 0.00,  0.00, 1.40), "Spine"),
        ("Neck",        ( 0.00,  0.00, 1.40), ( 0.00, -0.01, 1.50), "Chest"),
        ("Head",        ( 0.00, -0.01, 1.50), ( 0.00, -0.01, 1.82), "Neck"),

        ("UpperArm_R",  (-0.22,  0.00, 1.35), (-0.40,  0.02, 1.15), "Chest"),
        ("Forearm_R",   (-0.40,  0.02, 1.15), (-0.56, -0.03, 0.96), "UpperArm_R"),
        ("Hand_R",      (-0.56, -0.03, 0.96), (-0.64, -0.05, 0.88), "Forearm_R"),

        ("UpperArm_L",  ( 0.22,  0.00, 1.35), ( 0.40,  0.02, 1.15), "Chest"),
        ("Forearm_L",   ( 0.40,  0.02, 1.15), ( 0.56, -0.03, 0.96), "UpperArm_L"),
        ("Hand_L",      ( 0.56, -0.03, 0.96), ( 0.64, -0.05, 0.88), "Forearm_L"),

        ("Thigh_R",     (-0.13,  0.00, 0.84), (-0.14, -0.02, 0.46), "Hips"),
        ("Shin_R",      (-0.14, -0.02, 0.46), (-0.14,  0.01, 0.08), "Thigh_R"),
        ("Foot_R",      (-0.14,  0.01, 0.08), (-0.14, -0.14, 0.03), "Shin_R"),

        ("Thigh_L",     ( 0.13,  0.00, 0.84), ( 0.14, -0.02, 0.46), "Hips"),
        ("Shin_L",      ( 0.14, -0.02, 0.46), ( 0.14,  0.01, 0.08), "Thigh_L"),
        ("Foot_L",      ( 0.14,  0.01, 0.08), ( 0.14, -0.14, 0.03), "Shin_L"),
    ]

    arm_data = bpy.data.armatures.new("Player_Caveman_Arm")
    arm_obj = bpy.data.objects.new("Player_Caveman_Rig", arm_data)
    col.objects.link(arm_obj)

    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')

    eb = arm_data.edit_bones
    created = {}
    for bname, h, t, parent_name in bones_spec:
        b = eb.new(bname)
        b.head = Vector(h)
        b.tail = Vector(t)
        if parent_name and parent_name in created:
            b.parent = created[parent_name]
        created[bname] = b
    bpy.ops.object.mode_set(mode='OBJECT')

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm_obj

    # Smooth distance-to-bone-segment skinning weights (keeps head/hair locked to Head & limbs cleanly separated!)
    def seg_dist(p, a, b):
        ab = b - a
        l2 = ab.length_squared
        if l2 < 1e-6:
            return (p - a).length
        t = clamp01((p - a).dot(ab) / l2)
        return (p - (a + ab * t)).length

    segs = [(bname, Vector(h), Vector(t)) for bname, h, t, _ in bones_spec]
    vgs = {bname: mesh_obj.vertex_groups.new(name=bname) for bname, _, _ in segs}

    for v in mesh_obj.data.vertices:
        p = v.co
        # Hair spikes & head above z=1.48 stick cleanly to Head bone
        if p.z > 1.48:
            vgs["Head"].add([v.index], 1.0, 'REPLACE')
            continue
        # Exclude Head bone for lower body/arms so hanging hair near shoulders doesn't pull arms
        dists = sorted(((seg_dist(p, a, b), bname) for bname, a, b in segs), key=lambda x: x[0])
        d0, b0 = dists[0]
        if len(dists) > 1 and dists[1][0] < d0 * 1.45:
            d1, b1 = dists[1]
            w0 = 1.0 / max(d0, 0.015)
            w1 = 1.0 / max(d1, 0.015)
            s = w0 + w1
            vgs[b0].add([v.index], w0 / s, 'REPLACE')
            vgs[b1].add([v.index], w1 / s, 'REPLACE')
        else:
            vgs[b0].add([v.index], 1.0, 'REPLACE')

    return arm_obj, mesh_obj


# ==============================================================================
# EXPORT & STUDIO PREVIEW RENDERS
# ==============================================================================

def export_glb(objs, filepath):
    saved = [(o, o.location.copy(), o.rotation_euler.copy(), o.scale.copy()) for o in objs]
    root = objs[0]
    root.location = (0, 0, 0)
    root.rotation_euler = (0, 0, 0)
    root.scale = (1, 1, 1)
    bpy.context.view_layer.update()

    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        use_selection=True,
        export_format='GLB',
        export_yup=True,
        export_skins=True,
    )
    for o, loc, rot, scl in saved:
        o.location = loc
        o.rotation_euler = rot
        o.scale = scl


def setup_studio(col_studio):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.filter_size = 0.01  # Crisp PS1 sharp pixels!

    # Warm Oros studio floor + soft muted sage-ochre cyclorama
    mat_floor = make_ps1_mat("Studio_Floor", (0.24, 0.20, 0.14), (0.16, 0.13, 0.09), (0.32, 0.27, 0.19), pattern="cobble", seed=701)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=24.0)
    floor = finalize_ps1_mesh("Studio_Floor", bm, [mat_floor], col_studio, uv_density=0.5, ao_min=0.88, ao_max=0.95)
    floor.location = (0.0, 0.0, -0.005)

    world = bpy.data.worlds.new("PrimalStudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.38, 0.45, 0.48, 1.0)
        bg.inputs["Strength"].default_value = 0.72

    def add_area(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name, type='AREA')
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        col_studio.objects.link(lo)
        return lo

    add_area("Key",  (-3.2, -3.6, 3.6), (0.2, 0.0, 1.0), 280.0, 2.2, (1.0, 0.88, 0.72))
    add_area("Fill", ( 3.4, -2.6, 2.2), (0.2, 0.0, 1.0), 115.0, 3.2, (0.76, 0.88, 1.0))
    add_area("Rim",  ( 0.4,  3.4, 2.8), (0.2, 0.0, 1.1), 165.0, 2.5, (1.0, 0.82, 0.68))

    cam_data = bpy.data.cameras.new("Preview_Cam")
    cam_data.lens = 46.0
    cam = bpy.data.objects.new("Preview_Cam", cam_data)
    col_studio.objects.link(cam)
    scene.camera = cam
    return cam


def aim_cam(cam, loc, target, lens=46.0):
    cam.location = Vector(loc)
    cam.data.lens = lens
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()


def main():
    clear_scene()
    scene = bpy.context.scene

    col_char = ensure_collection("01_Character_Caveman")
    col_weap = ensure_collection("02_Weapons_Stone")
    col_studio = ensure_collection("03_Studio_Showcase")

    rig, char_mesh = build_caveman_character(col_char)
    knife = build_stone_knife(col_weap)
    spear = build_stone_spear(col_weap)

    print(f"Caveman: verts={len(char_mesh.data.vertices)}, polys={len(char_mesh.data.polygons)}")
    print(f"Stone Knife: verts={len(knife.data.vertices)}, polys={len(knife.data.polygons)}")
    print(f"Stone Spear: verts={len(spear.data.vertices)}, polys={len(spear.data.polygons)}")

    # Export clean Godot .glb files at world origin!
    export_glb([rig, char_mesh], os.path.join(CHAR_EXPORT_DIR, "player_caveman.glb"))
    export_glb([knife], os.path.join(WEAP_EXPORT_DIR, "weapon_stone_knife.glb"))
    export_glb([spear], os.path.join(WEAP_EXPORT_DIR, "weapon_stone_spear.glb"))

    # Arrange showcase layout matching the user's sketch (Caveman on left, Spear middle-right, Knife right!)
    rig.location = (-0.58, 0.0, 0.0)
    spear.location = (0.64, 0.0, 0.92)
    spear.rotation_euler = Euler((0.0, math.radians(-14.0), math.radians(10.0)), 'XYZ')
    knife.location = (1.34, -0.05, 0.94)
    knife.rotation_euler = Euler((0.0, math.radians(-26.0), math.radians(8.0)), 'XYZ')
    knife.scale = (1.65, 1.65, 1.65)  # Slightly scaled in showcase so blade/handle read clearly next to caveman

    cam = setup_studio(col_studio)

    # Render 1: Full Character + Weapons Showcase (matching sketch layout, nothing cropped!)
    aim_cam(cam, loc=(0.35, -4.95, 1.28), target=(0.30, 0.0, 1.06), lens=42.0)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = os.path.join(RENDER_DIR, "preview_player_weapons.png")
    bpy.ops.render.render(write_still=True)

    # Render 2: Close-up of Stone Spear (branch + grass lashing + cobble head) & Stone Knife (knapped cobble)
    rig.hide_render = True
    char_mesh.hide_render = True
    knife.scale = (1.0, 1.0, 1.0)
    spear.location = (-0.06, 0.0, 0.16)
    spear.rotation_euler = Euler((0.0, math.radians(-12.0), math.radians(10.0)), 'XYZ')
    knife.location = (0.28, 0.0, 0.92)
    knife.rotation_euler = Euler((0.0, math.radians(-22.0), math.radians(-8.0)), 'XYZ')

    aim_cam(cam, loc=(0.06, -1.35, 1.02), target=(0.06, 0.0, 1.00), lens=46.0)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = os.path.join(RENDER_DIR, "preview_weapons_closeup.png")
    bpy.ops.render.render(write_still=True)

    # Restore clean showcase transforms & visibility before saving .blend
    rig.hide_render = False
    char_mesh.hide_render = False
    rig.location = (-0.58, 0.0, 0.0)
    spear.location = (0.64, 0.0, 0.92)
    spear.rotation_euler = Euler((0.0, math.radians(-14.0), math.radians(10.0)), 'XYZ')
    knife.location = (1.34, -0.05, 0.94)
    knife.rotation_euler = Euler((0.0, math.radians(-26.0), math.radians(8.0)), 'XYZ')
    knife.scale = (1.0, 1.0, 1.0)
    aim_cam(cam, loc=(0.35, -4.95, 1.28), target=(0.30, 0.0, 1.06), lens=42.0)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print("DONE! Saved Caveman & Stone Weapons to:", BLEND_OUT)


if __name__ == "__main__":
    main()
