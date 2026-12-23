import bpy
import bmesh
import math
import os
import random
import shutil
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — MODULAR ICE GLACIER KIT & HERO PROPS (ZONE 1 VERTICAL SLICE)
# Exports 8 Godot-ready .glb pieces with invisible simplified `-colonly` colliders:
#   1. ice_wall_overhang.glb     (16m x 11m x 26m concave overhanging glacier cliff)
#   2. ice_wall_sheer.glb        (18m x 10m x 28m fluted vertical glacier cliff)
#   3. ice_arch_gate.glb         (24m span, 11m x 10m clear walkthrough ice arch)
#   4. ice_pillar_spire.glb      (6m x 20m jagged glacier crystal spire)
#   5. ice_boulder_cluster.glb   (6.5m x 5.2m x 3.8m fallen ice & frost rocks)
#   6. ice_cave_portal.glb       (24m x 22m x 17m deep walkable hollow ice cave)
#   7. hero_stag_remains.glb     (4.6m span prehistoric stag skull, antlers & ribs)
#   8. hero_windbent_snow_pine.glb (13.5m wind-sculpted sub-arctic frosted pine)
# ==============================================================================

OUTPUT_DIR = r"D:\UIT\NamBonUIT\primalps1"
BLEND_PATH = os.path.join(OUTPUT_DIR, "blender", "kit_ice_glacier.blend")
EXPORT_DIR = os.path.join(OUTPUT_DIR, "exports", "kits", "ice")
GODOT_KIT_DIR = os.path.join(OUTPUT_DIR, "demo_godot", "assets", "kits", "ice")
RENDER_PATH = os.path.join(OUTPUT_DIR, "renders", "preview_kit_ice_glacier.png")

os.makedirs(os.path.dirname(BLEND_PATH), exist_ok=True)
os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(GODOT_KIT_DIR, exist_ok=True)
os.makedirs(os.path.dirname(RENDER_PATH), exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def clamp01(v):
    return max(0.0, min(1.0, v))


def lerp(a, b, t):
    return a * (1.0 - t) + b * t


def lerp3(c1, c2, t):
    return (
        c1[0] + (c2[0] - c1[0]) * t,
        c1[1] + (c2[1] - c1[1]) * t,
        c1[2] + (c2[2] - c1[2]) * t,
    )


def smoothstep(e0, e1, x):
    if abs(e1 - e0) < 1e-6:
        return 1.0 if x >= e1 else 0.0
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def noise2(x, y, seed=0.0):
    return (
        math.sin(x * 0.42 + seed) * math.cos(y * 0.39 - seed * 0.7) * 0.55
        + math.sin(x * 0.91 - y * 0.77 + seed * 1.3) * 0.30
        + math.cos(x * 1.85 + y * 1.62 - seed * 0.5) * 0.15
    )


def ridge2(x, y, seed=0.0):
    a = 1.0 - abs(math.sin(x * 0.55 + math.cos(y * 0.35 + seed) * 1.1 + seed))
    b = 1.0 - abs(math.sin((x * 0.8 - y * 0.6) * 1.15 - seed * 0.6))
    return clamp01((a ** 1.7) * 0.65 + (b ** 1.6) * 0.35)


# ==============================================================================
# PROCEDURAL MODERN-RETRO GLACIER TEXTURES & MATERIALS
# ==============================================================================

def make_procedural_image(name, mode, size=256, seed=101):
    if name in bpy.data.images:
        return bpy.data.images[name]
    rng = random.Random(seed)
    has_alpha = (mode == "snow_pine_leaf")
    img = bpy.data.images.new(name, width=size, height=size, alpha=has_alpha)
    pix = [0.0] * (size * size * 4)

    gsize = 16
    grid = [[rng.random() for _ in range(gsize)] for _ in range(gsize)]

    def sample_g(u, v):
        fx = (u % 1.0) * gsize
        fy = (v % 1.0) * gsize
        x0, y0 = int(fx) % gsize, int(fy) % gsize
        x1, y1 = (x0 + 1) % gsize, (y0 + 1) % gsize
        tx, ty = fx - math.floor(fx), fy - math.floor(fy)
        tx = tx * tx * (3.0 - 2.0 * tx)
        ty = ty * ty * (3.0 - 2.0 * ty)
        a = lerp(grid[y0][x0], grid[y0][x1], tx)
        b = lerp(grid[y1][x0], grid[y1][x1], tx)
        return lerp(a, b, ty)

    if mode == "snow_pine_leaf":
        def set_px(px, py, r, g, b, a=1.0):
            if 0 <= px < size and 0 <= py < size:
                idx = (py * size + px) * 4
                pix[idx] = clamp01(r)
                pix[idx + 1] = clamp01(g)
                pix[idx + 2] = clamp01(b)
                pix[idx + 3] = clamp01(a)

        def draw_blob(cx, cy, rad, cd, cm, ch, dens=0.80):
            ir = int(math.ceil(rad))
            for dy in range(-ir, ir + 1):
                for dx in range(-ir, ir + 1):
                    if dx * dx + dy * dy <= rad * rad and rng.random() < dens:
                        lit = clamp01(0.45 + (dy / max(rad, 1.0)) * 0.45 + rng.uniform(-0.14, 0.14))
                        c = lerp3(cd, cm, lit * 1.5) if lit < 0.58 else lerp3(cm, ch, (lit - 0.58) / 0.42)
                        set_px(int(cx + dx), int(cy + dy), c[0], c[1], c[2], 1.0)

        # Central frosted branch stem
        mid = size // 2
        for y in range(int(size * 0.06), int(size * 0.90)):
            for dx in (-1, 0, 1):
                set_px(mid + dx, y, 0.22, 0.20, 0.19, 1.0)
        c_dark = (0.08, 0.17, 0.16)
        c_mid = (0.18, 0.30, 0.27)
        c_frost = (0.84, 0.92, 0.98)
        for b in range(34):
            by = int(size * 0.10 + b * (size * 0.78 / 34.0))
            side = -1 if b % 2 == 0 else 1
            length = lerp(size * 0.38, size * 0.12, clamp01(b / 33.0)) * rng.uniform(0.78, 1.15)
            for s in range(int(length)):
                t = s / max(length, 1.0)
                fx = mid + side * s * 0.95
                fy = by + s * 0.26 + math.sin(t * math.pi) * 2.5
                draw_blob(fx, fy, rng.uniform(2.2, 3.8), c_dark, c_mid, c_frost, dens=0.78)
        img.pixels.foreach_set(pix)
        img.pack()
        return img

    for y in range(size):
        v = y / size
        for x in range(size):
            u = x / size
            n1 = sample_g(u, v)
            n2 = sample_g(u * 2.3 + 0.17, v * 2.3 + 0.41)
            grain = rng.uniform(-0.04, 0.04)
            idx = (y * size + x) * 4

            if mode == "glacier_ice":
                # Clean stratified translucent glacier ice with sharp diagonal shear fractures (no blobby loops!)
                flute = math.sin((u * 5.0 + v * 1.0 + (n1 - 0.5) * 0.45) * math.tau) * 0.5 + 0.5
                strata = math.sin((v * 7.0 + u * 2.0 + (n2 - 0.5) * 0.35) * math.tau) * 0.5 + 0.5
                # Crisp linear diagonal glacier shear cracks
                shear_a = abs(math.sin((u * 3.0 + v * 2.0 + (n1 - 0.5) * 0.28) * math.tau))
                shear_b = abs(math.sin((u * 2.0 - v * 5.0 + (n2 - 0.5) * 0.22) * math.tau))
                base_v = clamp01(0.68 + flute * 0.14 + strata * 0.12 + (n1 - 0.5) * 0.12 + grain * 0.7)
                r, g, b = base_v * 0.90, base_v * 0.97, min(1.0, base_v * 1.03)
                # Subtle crisp dark cyan hairline fractures
                if shear_a < 0.045 or shear_b < 0.032:
                    r *= 0.72
                    g *= 0.88
                    b *= 0.98
                # Bright frost streaks catching light along shear ridges
                elif shear_a < 0.10:
                    r = lerp(r, 0.98, 0.38)
                    g = lerp(g, 0.99, 0.38)
                    b = lerp(b, 1.00, 0.38)
            elif mode == "glacier_snow":
                drift = math.sin((u * 3.0 + v * 6.0 + n1 * 0.8) * math.tau) * 0.5 + 0.5
                t = clamp01(0.76 + drift * 0.14 + n2 * 0.10 + grain * 0.6)
                r, g, b = t * 0.93, t * 0.96, min(1.0, t * 1.02)
            elif mode == "frost_rock":
                strata = math.sin((v * 8.0 + n1 * 1.0) * math.tau) * 0.5 + 0.5
                crack = abs(math.sin((u * 5.0 + n2 * 1.2) * math.tau))
                t = clamp01(0.24 + strata * 0.24 + n1 * 0.16 + grain)
                if crack < 0.11:
                    t *= 0.55
                r, g, b = t * 0.88, t * 0.94, t * 1.05
            elif mode == "bone":
                streak = math.sin((v * 14.0 + n1 * 0.7) * math.tau) * 0.5 + 0.5
                t = clamp01(0.62 + streak * 0.16 + (n2 - 0.5) * 0.20 + grain)
                if n1 < 0.18:
                    t *= 0.74
                r, g, b = t * 0.96, t * 0.92, t * 0.84
            else:  # frosted pine bark
                ridge = math.sin((u * 14.0 + n1 * 0.8) * math.tau) * 0.5 + 0.5
                t = clamp01(0.18 + ridge * 0.26 + n2 * 0.10 + grain)
                r, g, b = t * 0.95, t * 0.84, t * 0.76
                if n1 > 0.72 and ridge > 0.62:
                    r, g, b = lerp3((r, g, b), (0.86, 0.92, 0.98), 0.72)

            pix[idx] = clamp01(r)
            pix[idx + 1] = clamp01(g)
            pix[idx + 2] = clamp01(b)
            pix[idx + 3] = 1.0

    img.pixels.foreach_set(pix)
    img.pack()
    return img


def make_kit_mat(name, mode, size=256, seed=101, roughness=0.92, specular=0.05, use_vcol=True, alpha_clip=False):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_procedural_image(f"Tex_{name}", mode, size=size, seed=seed)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    tex.location = (-560, 260)

    if use_vcol:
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
    else:
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if alpha_clip:
        links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        if hasattr(mat, "blend_method"):
            mat.blend_method = 'CLIP'
        mat.use_backface_culling = False

    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


# ==============================================================================
# MESH FINALIZATION & TRIPLANAR UV + GLACIAL VERTEX COLOR SHADING
# ==============================================================================

def finalize_glacial_mesh(name, bm, materials, col, uv_scale=0.14, color_fn=None, flat_threshold=0.72, is_collider=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.verts.index_update()
    for f in bm.faces:
        f.normal_update()
    for v in bm.verts:
        v.normal_update()

    if not is_collider:
        uv_layer = bm.loops.layers.uv.verify()
        col_layer = bm.loops.layers.color.verify() if bm.loops.layers.color.get("Col") else bm.loops.layers.color.new("Col")
        if col_layer.name != "Col":
            col_layer = bm.loops.layers.color.new("Col")

        vcols = {}
        for v in bm.verts:
            vcols[v.index] = color_fn(v.co, v.normal) if color_fn else (1.0, 1.0, 1.0, 1.0)

        for f in bm.faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in f.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    loop[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
                elif ax >= ay:
                    loop[uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    loop[uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)
                loop[col_layer] = vcols[loop.vert.index]

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)

    if not is_collider:
        for p in mesh.polygons:
            # Crisp faceted ice faces; smooth only gentle snow caps!
            p.use_smooth = (p.normal.z > flat_threshold)
        for m in materials:
            mesh.materials.append(m)

    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    return obj


def glacier_wall_vcol(co, normal, z_max=26.0, seed=0.0):
    """Rich Far Cry Primal glacial palette: cobalt core shadow -> cyan translucent ribs -> snow cornice."""
    hz = clamp01((co.z + 2.0) / max(z_max + 2.0, 1.0))
    up = max(0.0, normal.z)
    overhang = clamp01(-normal.z)
    rg = ridge2(co.x * 0.35, co.z * 0.28, seed=seed)
    n = noise2(co.x * 0.25, co.z * 0.25, seed=seed + 3.0)

    c_deep_ice = (0.16, 0.42, 0.68)   # Deep translucent glacial cobalt shadow
    c_mid_ice  = (0.44, 0.75, 0.90)   # Sculpted cyan-blue ice wall
    c_frost_hi = (0.78, 0.92, 0.98)   # Crystalline sunlit edge highlight
    c_snow     = (0.95, 0.98, 1.00)   # Crisp snow cap

    # Base vertical gradient: deep glacial blue at base & overhang undersides -> luminous pale cyan aloft
    col = lerp3(c_deep_ice, c_mid_ice, smoothstep(0.04, 0.52, hz))
    col = lerp3(col, c_frost_hi, clamp01(rg * 0.55 + smoothstep(0.55, 0.95, hz) * 0.45))
    # Deepen overhang underside crevices for bold architectural drama
    col = lerp3(col, (0.12, 0.34, 0.58), overhang * 0.68)
    # Crisp snow cap on upward ledges & top cornice
    snow_w = smoothstep(0.38, 0.72, up + n * 0.18 + smoothstep(0.76, 0.98, hz) * 0.35)
    col = lerp3(col, c_snow, snow_w)
    # Grounded contact AO at bottom skirt
    base_ao = lerp(0.68, 1.0, smoothstep(-1.0, 4.5, co.z))
    return (clamp01(col[0] * base_ao), clamp01(col[1] * base_ao), clamp01(col[2] * base_ao), 1.0)


def add_icicle(bm, base_pos, length, radius, segs=5, mat_idx=0):
    ring = []
    for i in range(segs):
        a = math.tau * i / segs
        r_j = radius * (0.82 + 0.32 * ((i * 7) % 3) / 2.0)
        ring.append(bm.verts.new(base_pos + Vector((math.cos(a) * r_j, math.sin(a) * r_j, 0.15))))
    tip = bm.verts.new(base_pos + Vector((0.0, 0.0, -length)))
    for i in range(segs):
        ni = (i + 1) % segs
        f = bm.faces.new((ring[ni], ring[i], tip))
        f.material_index = mat_idx
    f_cap = bm.faces.new(ring)
    f_cap.material_index = mat_idx


def add_tapered_limb(bm, p0, p1, r0, r1, segs=6, mat_idx=0, cap_ends=False):
    p0 = Vector(p0)
    p1 = Vector(p1)
    axis = p1 - p0
    if axis.length < 1e-4:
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
        ni = (i + 1) % segs
        f = bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
        f.material_index = mat_idx
    if cap_ends:
        f0 = bm.faces.new(list(reversed(ring0)))
        f0.material_index = mat_idx
        f1 = bm.faces.new(ring1)
        f1.material_index = mat_idx


def add_faceted_chunk(bm, center, scale, subs=2, jitter=0.28, seed=1, mat_idx=0, shear_x=0.0):
    rng = random.Random(seed)
    res = bmesh.ops.create_icosphere(bm, subdivisions=subs, radius=1.0)
    verts = res["verts"]
    for v in verts:
        co = v.co
        # Angular faceted ice/rock plane slicing
        n = noise2(co.x * 2.5 + seed, co.y * 2.5 - co.z * 1.8, seed=seed)
        fac = 1.0 + n * jitter + rng.uniform(-jitter * 0.35, jitter * 0.35)
        x = co.x * scale[0] * fac + co.z * shear_x
        y = co.y * scale[1] * fac
        z = co.z * scale[2] * fac
        v.co = Vector((center[0] + x, center[1] + y, center[2] + z))
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx


# ==============================================================================
# PIECE 1 & 2: OVERHANGING & SHEER GLACIER CANYON WALLS (+ `-colonly`)
# Front cliff face faces -Y (into canyon), back embeds into terrain (+Y).
# ==============================================================================

def build_glacier_wall(name, col, mats, width=16.0, depth=10.5, height=26.0, overhang=5.6, seed=1.0, sheer=False):
    bm = bmesh.new()
    nx, nz = 20, 16
    z_bot = -6.5  # Deep buried skirt so walls NEVER float on steep canyon slopes!

    def front_profile(u, v):
        """Return (x, y, z) for sculpted organic canyon-facing cliff surface (-Y side)."""
        # Break the rectangular brick silhouette: flare base wide, taper & jag organically upward!
        width_taper = lerp(1.16, 0.78, v ** 1.25) + math.sin(v * math.pi * 2.5 + seed) * 0.07
        x = (u - 0.5) * width * width_taper
        # Diagonal asymmetric jagged glacial skyline (peaks higher on one side, steps down jaggedly!)
        diag_crest = (0.82 + 0.30 * smoothstep(0.10, 0.85, u if not sheer else (1.0 - u)))
        top_h = height * diag_crest + (ridge2(x * 0.24, seed * 2.3, seed=seed) - 0.38) * 5.2
        z = lerp(z_bot, top_h, v)
        # Concave overhang curve or sheer fractured buttress (no ugly horizontal box steps!)
        if sheer:
            curve_y = -2.2 * math.sin(v * math.pi * 0.88) + math.sin((u * 2.5 + v * 1.8) * math.pi + seed) * 1.35
        else:
            curve_y = -overhang * (math.sin(clamp01((v - 0.10) / 0.88) * math.pi) ** 1.15)
            curve_y -= 1.5 * smoothstep(0.62, 0.96, v)
        # Bold vertical glacial flutes & diagonal fracture ribs!
        flute = (ridge2(x * 0.22 + z * 0.06, z * 0.12, seed=seed) - 0.45) * 3.4
        strata = math.sin((v * 5.5 + u * 1.4) * math.pi + noise2(x * 0.16, seed, seed=seed) * 1.6) * 0.85
        # Round/taper side ends smoothly backward so walls look like natural sculpted crags, NOT flat slabs!
        edge_taper = smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.78, 1.0, u))
        y = (curve_y + flute + strata) * (0.35 + 0.65 * edge_taper) + (1.0 - edge_taper) * 2.8
        return Vector((x, y, z))

    def back_profile(u, v):
        width_taper = lerp(1.20, 0.84, v ** 1.2)
        x = (u - 0.5) * width * width_taper
        diag_crest = (0.80 + 0.26 * smoothstep(0.10, 0.85, u if not sheer else (1.0 - u)))
        top_h = height * 0.94 * diag_crest + (ridge2(x * 0.24, seed * 2.3, seed=seed) - 0.38) * 3.6
        z = lerp(z_bot, top_h, v)
        back_slope = lerp(depth * 1.08, depth * 0.48, v)
        y = back_slope + noise2(x * 0.18, z * 0.18, seed=seed + 10.0) * 1.4
        return Vector((x, y, z))

    front_grid = [[bm.verts.new(front_profile(ix / nx, iz / nz)) for ix in range(nx + 1)] for iz in range(nz + 1)]
    back_grid = [[bm.verts.new(back_profile(ix / nx, iz / nz)) for ix in range(nx + 1)] for iz in range(nz + 1)]

    # Front sculpted face
    for iz in range(nz):
        for ix in range(nx):
            v00, v10 = front_grid[iz][ix], front_grid[iz][ix + 1]
            v11, v01 = front_grid[iz + 1][ix + 1], front_grid[iz + 1][ix]
            # Split into diagonal triangles for authentic faceted low-poly ice look
            if (ix + iz) % 2 == 0:
                f1 = bm.faces.new((v00, v10, v11))
                f2 = bm.faces.new((v00, v11, v01))
            else:
                f1 = bm.faces.new((v00, v10, v01))
                f2 = bm.faces.new((v10, v11, v01))
            f1.material_index = 0
            f2.material_index = 0

    # Back face
    for iz in range(nz):
        for ix in range(nx):
            f = bm.faces.new((back_grid[iz][ix + 1], back_grid[iz][ix], back_grid[iz + 1][ix], back_grid[iz + 1][ix + 1]))
            f.material_index = 0

    # Top snow-capped cornice ridge (material 1 = Snow!)
    for ix in range(nx):
        f = bm.faces.new((front_grid[nz][ix], front_grid[nz][ix + 1], back_grid[nz][ix + 1], back_grid[nz][ix]))
        f.material_index = 1

    # Bottom cap
    for ix in range(nx):
        f = bm.faces.new((back_grid[0][ix], back_grid[0][ix + 1], front_grid[0][ix + 1], front_grid[0][ix]))
        f.material_index = 0

    # Left & right side caps
    for iz in range(nz):
        f_l = bm.faces.new((back_grid[iz][0], front_grid[iz][0], front_grid[iz + 1][0], back_grid[iz + 1][0]))
        f_r = bm.faces.new((front_grid[iz][nx], back_grid[iz][nx], back_grid[iz + 1][nx], front_grid[iz + 1][nx]))
        f_l.material_index = 0
        f_r.material_index = 0

    # Hanging icicle fangs under overhang lip!
    if not sheer:
        rng = random.Random(int(seed * 100) + 7)
        for ix in range(2, nx - 1, 2):
            p_lip = front_grid[int(nz * 0.72)][ix].co
            ic_len = rng.uniform(2.2, 4.8)
            ic_rad = rng.uniform(0.30, 0.58)
            add_icicle(bm, p_lip + Vector((0.0, 0.35, -0.1)), ic_len, ic_rad, segs=5, mat_idx=0)

    vis_obj = finalize_glacial_mesh(
        name, bm, mats, col, uv_scale=0.11,
        color_fn=lambda co, n: glacier_wall_vcol(co, n, z_max=height, seed=seed),
        flat_threshold=0.80,
    )

    # Clean simplified `-colonly` collider (low-poly smooth wall shell — zero player snagging!)
    bm_c = bmesh.new()
    cnx, cnz = 5, 5
    cf = [[bm_c.verts.new(front_profile(ix / cnx, iz / cnz)) for ix in range(cnx + 1)] for iz in range(cnz + 1)]
    cb = [[bm_c.verts.new(back_profile(ix / cnx, iz / cnz)) for ix in range(cnx + 1)] for iz in range(cnz + 1)]
    for iz in range(cnz):
        for ix in range(cnx):
            bm_c.faces.new((cf[iz][ix], cf[iz][ix + 1], cf[iz + 1][ix + 1], cf[iz + 1][ix]))
            bm_c.faces.new((cb[iz][ix + 1], cb[iz][ix], cb[iz + 1][ix], cb[iz + 1][ix + 1]))
    for ix in range(cnx):
        bm_c.faces.new((cf[cnz][ix], cf[cnz][ix + 1], cb[cnz][ix + 1], cb[cnz][ix]))
        bm_c.faces.new((cb[0][ix], cb[0][ix + 1], cf[0][ix + 1], cf[0][ix]))
    for iz in range(cnz):
        bm_c.faces.new((cb[iz][0], cf[iz][0], cf[iz + 1][0], cb[iz + 1][0]))
        bm_c.faces.new((cf[iz][cnx], cb[iz][cnx], cb[iz + 1][cnx], cf[iz + 1][cnx]))
    col_obj = finalize_glacial_mesh(f"{name}-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 3: NATURAL GLACIER ARCH GATE (CHOKEPOINT PORTAL)
# Walkthrough axis along Y, arch spans X (-12m..+12m), inner gap ~11m wide x 10m tall!
# ==============================================================================

def build_ice_arch_gate(col, mats):
    bm = bmesh.new()
    n_arc = 22
    n_depth = 8
    depth_half = 5.5
    outer_rx, outer_rz = 13.8, 19.5
    inner_rx, inner_rz = 5.8, 10.6

    def build_arch_bm(target_bm, arc_steps, dep_steps, detail=1.0):
        inner_grid = []
        outer_grid = []
        for idp in range(dep_steps + 1):
            v = idp / dep_steps
            y_base = lerp(-depth_half, depth_half, v)
            in_row, out_row = [], []
            for ia in range(arc_steps + 1):
                u = ia / arc_steps
                ang = lerp(math.pi, 0.0, u)  # Left leg -> Crown -> Right leg
                ca, sa = math.cos(ang), math.sin(ang)

                # Angular crystalline pointed gothic glacier arch (breaks smooth igloo semicircle!)
                pointed_in = 1.0 + 0.24 * (sa ** 3.0)
                pointed_out = 1.0 + 0.28 * (sa ** 2.4) + 0.12 * math.sin(u * math.pi * 3.0)
                ix = ca * inner_rx
                iz = sa * inner_rz * pointed_in if (ia > 0 and ia < arc_steps) else -6.5
                if ia == 0 or ia == arc_steps:
                    iz = -6.5
                # Slight organic faceted irregularity (never blocks center path!)
                if detail > 0.0:
                    j_in = (ridge2(ix * 0.3, y_base * 0.35 + iz * 0.2, seed=4.2) - 0.5) * 1.25 * detail
                    ix += ca * abs(j_in) * 0.65  # pushes outward slightly so gap stays wide
                    iz += sa * j_in * 0.55

                # Outer massive glacial buttress + jagged snow bridge crown
                ox = ca * outer_rx
                oz = sa * outer_rz * pointed_out if (ia > 0 and ia < arc_steps) else -6.5
                if ia == 0 or ia == arc_steps:
                    oz = -6.5
                # Flared thick legs near bottom
                leg_flare = 1.0 + (1.0 - sa) * 0.26
                ox *= leg_flare
                if detail > 0.0:
                    j_out = (ridge2(ox * 0.22, y_base * 0.25 + oz * 0.18, seed=7.1) - 0.32) * 3.6 * detail
                    ox += ca * j_out
                    oz += sa * j_out * 0.95
                # Sculpted irregular front/back rim depth so arch face is NEVER flat!
                y_crag = math.sin(u * math.pi * 5.0 + 0.6) * 1.2 * detail
                y_in = y_base * (0.86 + 0.14 * (1.0 - sa)) + y_crag * 0.35
                y_out = y_base * (1.12 - 0.14 * sa) + y_crag
                in_row.append(target_bm.verts.new((ix, y_in, iz)))
                out_row.append(target_bm.verts.new((ox, y_out, oz)))
            inner_grid.append(in_row)
            outer_grid.append(out_row)

        # Inner vault & outer ridge faces
        for idp in range(dep_steps):
            for ia in range(arc_steps):
                fi = target_bm.faces.new((inner_grid[idp][ia], inner_grid[idp + 1][ia], inner_grid[idp + 1][ia + 1], inner_grid[idp][ia + 1]))
                fo = target_bm.faces.new((outer_grid[idp][ia + 1], outer_grid[idp + 1][ia + 1], outer_grid[idp + 1][ia], outer_grid[idp][ia]))
                if detail > 0.0:
                    fi.material_index = 0
                    fo.material_index = 1 if (0.28 < (ia / arc_steps) < 0.72) else 0

        # Front (-Y) and Back (+Y) arch rims
        for ia in range(arc_steps):
            ff = target_bm.faces.new((outer_grid[0][ia], outer_grid[0][ia + 1], inner_grid[0][ia + 1], inner_grid[0][ia]))
            fb = target_bm.faces.new((inner_grid[dep_steps][ia], inner_grid[dep_steps][ia + 1], outer_grid[dep_steps][ia + 1], outer_grid[dep_steps][ia]))
            if detail > 0.0:
                ff.material_index = 0
                fb.material_index = 0

        # Bottom leg bases (left & right)
        for idp in range(dep_steps):
            target_bm.faces.new((outer_grid[idp][0], inner_grid[idp][0], inner_grid[idp + 1][0], outer_grid[idp + 1][0]))
            target_bm.faces.new((inner_grid[idp][arc_steps], outer_grid[idp][arc_steps], outer_grid[idp + 1][arc_steps], inner_grid[idp + 1][arc_steps]))

        # Dramatic hanging icicles along both front & back arch eyebrows!
        if detail > 0.0:
            rng = random.Random(303)
            for edge_row in (inner_grid[0], inner_grid[dep_steps]):
                for ia in range(4, arc_steps - 3, 2):
                    p = edge_row[ia].co
                    if p.z > 6.5:
                        add_icicle(target_bm, p + Vector((0.0, 0.0, 0.25)), rng.uniform(1.8, 3.6), rng.uniform(0.26, 0.48), segs=5, mat_idx=0)

    build_arch_bm(bm, n_arc, n_depth, detail=1.0)
    vis_obj = finalize_glacial_mesh(
        "IceArchGate", bm, mats, col, uv_scale=0.11,
        color_fn=lambda co, n: glacier_wall_vcol(co, n, z_max=19.5, seed=4.2),
        flat_threshold=0.78,
    )

    bm_c = bmesh.new()
    build_arch_bm(bm_c, 10, 2, detail=0.0)
    col_obj = finalize_glacial_mesh("IceArchGate-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 4: JAGGED GLACIER CRYSTAL PILLAR / SPIRE
# ==============================================================================

def build_ice_pillar_spire(col, mats):
    bm = bmesh.new()
    spires = [
        # (bx, by, h, r_bot, r_top, lean_x, lean_y, segs, seed)
        ( 0.0,  0.0, 20.5, 2.9, 0.35,  0.8, -1.2, 7, 11),
        (-1.9,  0.8, 13.8, 2.0, 0.25, -1.1, -0.6, 6, 22),
        ( 1.7, -0.6, 11.4, 1.8, 0.22,  1.2,  0.4, 6, 33),
        ( 0.3,  1.6,  8.5, 1.6, 0.25, -0.4,  0.9, 5, 44),
    ]

    def build_spire(target_bm, bx, by, h, r_bot, r_top, lx, ly, segs, seed, levels=9, jagged=True):
        rng = random.Random(seed)
        rings = []
        z0 = -6.0  # Deep buried base so spires NEVER float on steep slopes!
        for iz in range(levels + 1):
            t = iz / levels
            z = lerp(z0, h, t)
            rad = lerp(r_bot, r_top, t ** 0.85)
            cx = bx + lx * (t ** 1.3)
            cy = by + ly * (t ** 1.3)
            ring = []
            for i in range(segs):
                a = math.tau * i / segs + (t * 0.25 if jagged else 0.0)
                rj = rad * (rng.uniform(0.76, 1.24) if (jagged and iz < levels) else 1.0)
                ring.append(target_bm.verts.new((cx + math.cos(a) * rj, cy + math.sin(a) * rj, z)))
            rings.append(ring)
        apex = target_bm.verts.new((bx + lx * 1.05, by + ly * 1.05, h + 1.2))
        for iz in range(levels):
            for i in range(segs):
                ni = (i + 1) % segs
                f = target_bm.faces.new((rings[iz][i], rings[iz][ni], rings[iz + 1][ni], rings[iz + 1][i]))
                f.material_index = 0
        for i in range(segs):
            ni = (i + 1) % segs
            f = target_bm.faces.new((rings[levels][i], rings[levels][ni], apex))
            f.material_index = 1 if jagged else 0
        target_bm.faces.new(list(reversed(rings[0])))

    for sp in spires:
        build_spire(bm, *sp, levels=9, jagged=True)
    vis_obj = finalize_glacial_mesh(
        "IcePillarSpire", bm, mats, col, uv_scale=0.14,
        color_fn=lambda co, n: glacier_wall_vcol(co, n, z_max=20.5, seed=8.0),
        flat_threshold=0.85,
    )

    bm_c = bmesh.new()
    build_spire(bm_c, 0.0, 0.0, 19.5, 3.3, 0.8, 0.5, -0.8, 6, 99, levels=3, jagged=False)
    col_obj = finalize_glacial_mesh("IcePillarSpire-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 5: FALLEN GLACIER ICE & FROST ROCK BOULDER CLUSTER
# ==============================================================================

def build_ice_boulder_cluster(col, mats):
    bm = bmesh.new()
    # Mix of sharp translucent ice shards (mat 0) and frosted dark alpine granite (mat 2)
    chunks = [
        (( 0.0,  0.0, 0.85), (2.5, 1.9, 1.95), 2, 0.30, 501, 0,  0.45),
        ((-2.2,  0.6, 0.35), (1.7, 1.5, 1.35), 2, 0.32, 502, 2, -0.20),
        (( 2.1, -0.5, 0.45), (1.6, 1.4, 1.55), 2, 0.32, 503, 0,  0.35),
        (( 0.6,  1.6, 0.25), (1.5, 1.2, 1.10), 1, 0.28, 504, 2, -0.15),
        ((-1.1, -1.4, 0.15), (1.3, 1.1, 0.85), 1, 0.28, 505, 0,  0.25),
    ]
    for c in chunks:
        add_faceted_chunk(bm, *c)

    def boulder_vcol(co, n):
        base = glacier_wall_vcol(co, n, z_max=3.8, seed=12.0)
        if n.z > 0.55:
            return lerp3(base[:3], (0.94, 0.97, 1.0), 0.72) + (1.0,)
        return base

    vis_obj = finalize_glacial_mesh("IceBoulderCluster", bm, mats, col, uv_scale=0.22, color_fn=boulder_vcol, flat_threshold=0.88)

    bm_c = bmesh.new()
    add_faceted_chunk(bm_c, (0.0, 0.0, 0.7), (3.4, 2.5, 1.8), subs=1, jitter=0.05, seed=509, mat_idx=0)
    col_obj = finalize_glacial_mesh("IceBoulderCluster-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 6: DEEP WALKABLE HOLLOW GLACIER ICE CAVE PORTAL
# Opening faces -Y; walkable arched chamber goes from y = -6m to y = +10m!
# ==============================================================================

def build_ice_cave_portal(col, mats):
    bm = bmesh.new()

    def build_cave_shell(target_bm, n_arc=22, n_dep=12, detail=1.0, add_floor=True):
        # Tunnel runs from wide walkable mouth y=-7.5m to solid back wall y=+10.5m
        # Vertical lower walls (z = -6.0 -> +2.6m) before arching overhead guarantee ZERO snagging!
        in_grid, out_grid = [], []
        for idp in range(n_dep + 1):
            t = idp / n_dep
            y = lerp(-7.5, 10.5, t)
            in_rx = lerp(6.2, 4.8, t ** 1.6)
            in_rz = lerp(7.8, 5.6, t ** 1.4)
            out_rx = lerp(12.6, 13.8, math.sin(t * math.pi * 0.7))
            out_rz = lerp(15.6, 18.2, math.sin(t * math.pi * 0.65))
            in_row, out_row = [], []
            for ia in range(n_arc + 1):
                u = ia / n_arc
                # Index 0 & n_arc: buried skirt (-6.0); index 1 & n_arc-1: vertical side knee (+2.4m);
                # middle indices: pointed crystalline gothic arch!
                if ia == 0:
                    ix, iz = -in_rx, -6.0
                    ox, oz = -out_rx * 1.22, -6.0
                elif ia == n_arc:
                    ix, iz = in_rx, -6.0
                    ox, oz = out_rx * 1.22, -6.0
                else:
                    u_arch = (ia - 1) / float(n_arc - 2)
                    ang = lerp(math.pi, 0.0, u_arch)
                    ca, sa = math.cos(ang), math.sin(ang)
                    pt_in = 1.0 + 0.22 * (sa ** 3.0)
                    pt_out = 1.0 + 0.34 * (sa ** 2.2) + 0.14 * math.sin(u_arch * math.pi * 4.0 + t * 2.0)
                    ix = ca * in_rx
                    iz = 2.2 + sa * (in_rz - 2.0) * pt_in
                    ox = ca * out_rx * (1.0 + (1.0 - sa) * 0.18)
                    oz = 1.5 + sa * (out_rz - 1.5) * pt_out
                    if detail > 0.0:
                        ri = (ridge2(ix * 0.25, y * 0.28 + iz * 0.22, seed=19.0) - 0.5) * 1.15 * detail
                        ix += ca * abs(ri) * 0.65  # pushes outward only so interior stays wide!
                        iz += sa * abs(ri) * 0.35
                        ro = (ridge2(ox * 0.18, y * 0.22 + oz * 0.16, seed=23.0) - 0.32) * 4.0 * detail
                        ox += ca * ro
                        oz += sa * ro * 0.92
                y_j = math.sin(u * math.pi * 5.0) * 1.2 * detail * (1.0 - t)
                in_row.append(target_bm.verts.new((ix, y + y_j * 0.25, iz)))
                out_row.append(target_bm.verts.new((ox, y + y_j + (0.9 if idp == n_dep else 0.0), oz)))
            in_grid.append(in_row)
            out_grid.append(out_row)

        for idp in range(n_dep):
            for ia in range(n_arc):
                fi = target_bm.faces.new((in_grid[idp][ia], in_grid[idp + 1][ia], in_grid[idp + 1][ia + 1], in_grid[idp][ia + 1]))
                fo = target_bm.faces.new((out_grid[idp][ia + 1], out_grid[idp + 1][ia + 1], out_grid[idp + 1][ia], out_grid[idp][ia]))
                if detail > 0.0:
                    fi.material_index = 0
                    fo.material_index = 1 if (0.24 < ia / n_arc < 0.76) else 0

        # Front cave mouth rim (-Y)
        for ia in range(n_arc):
            f = target_bm.faces.new((out_grid[0][ia], out_grid[0][ia + 1], in_grid[0][ia + 1], in_grid[0][ia]))
            if detail > 0.0:
                f.material_index = 0

        # Solid back closure wall at y = +10.5m (seals the cave chamber cleanly!)
        back_center_in = target_bm.verts.new((0.0, 10.2, 2.6))
        back_center_out = target_bm.verts.new((0.0, 12.8, 5.5))
        for ia in range(n_arc):
            fi = target_bm.faces.new((in_grid[n_dep][ia + 1], in_grid[n_dep][ia], back_center_in))
            fo = target_bm.faces.new((out_grid[n_dep][ia], out_grid[n_dep][ia + 1], back_center_out))
            if detail > 0.0:
                fi.material_index = 0
                fo.material_index = 0
        target_bm.faces.new((in_grid[n_dep][0], in_grid[n_dep][n_arc], back_center_in))
        target_bm.faces.new((out_grid[n_dep][n_arc], out_grid[n_dep][0], back_center_out))

        # Bottom skirts
        for idp in range(n_dep):
            target_bm.faces.new((out_grid[idp][0], in_grid[idp][0], in_grid[idp + 1][0], out_grid[idp + 1][0]))
            target_bm.faces.new((in_grid[idp][n_arc], out_grid[idp][n_arc], out_grid[idp + 1][n_arc], in_grid[idp + 1][n_arc]))

        # Smooth, gently sloped walkable packed-ice cave floor (covers uneven terrain slopes inside!)
        if add_floor:
            fl_rows = []
            fn_y = 6 if detail > 0.0 else 3
            for iy in range(fn_y + 1):
                tf = iy / float(fn_y)
                fy = lerp(-8.2, 10.6, tf)
                # Gentle 0.35m entry ramp from ground (-0.35 at y=-8.2 -> +0.25 inside chamber)
                fz = lerp(-0.35, 0.25, smoothstep(0.0, 0.22, tf)) + (0.08 * math.sin(tf * math.pi * 3.0) if detail > 0.0 else 0.0)
                fw = lerp(6.6, 5.2, tf ** 1.4)
                fl_rows.append((
                    target_bm.verts.new((-fw, fy, fz)),
                    target_bm.verts.new((0.0, fy, fz + (0.04 if detail > 0.0 else 0.0))),
                    target_bm.verts.new((fw, fy, fz)),
                ))
            for iy in range(fn_y):
                f1 = target_bm.faces.new((fl_rows[iy][0], fl_rows[iy][1], fl_rows[iy + 1][1], fl_rows[iy + 1][0]))
                f2 = target_bm.faces.new((fl_rows[iy][1], fl_rows[iy][2], fl_rows[iy + 1][2], fl_rows[iy + 1][1]))
                if detail > 0.0:
                    f1.material_index = 1
                    f2.material_index = 1

        # Menacing icicle teeth hanging HIGH above head height (z > 5.8m, bottom always > 3.6m!)
        if detail > 0.0:
            rng = random.Random(606)
            for ia in range(4, n_arc - 3, 2):
                p = in_grid[0][ia].co
                if p.z > 5.8:
                    add_icicle(target_bm, p + Vector((0.0, 0.35, 0.25)), rng.uniform(1.3, 2.3), rng.uniform(0.22, 0.38), segs=5, mat_idx=0)

    build_cave_shell(bm, n_arc=22, n_dep=12, detail=1.0, add_floor=True)

    def cave_vcol(co, n):
        base = glacier_wall_vcol(co, n, z_max=18.0, seed=19.0)
        # Darken deep interior walls for moody cave depth, keep floor crisp frosted blue-white
        if n.z > 0.85 and abs(co.x) < 6.4 and co.z < 1.0:
            return (0.76, 0.88, 0.96, 1.0)
        depth_ao = lerp(1.0, 0.48, smoothstep(-4.0, 9.0, co.y) * (1.0 - smoothstep(4.5, 11.0, abs(co.x))))
        return (base[0] * depth_ao, base[1] * depth_ao, base[2] * depth_ao, 1.0)

    vis_obj = finalize_glacial_mesh("IceCavePortal", bm, mats, col, uv_scale=0.11, color_fn=cave_vcol, flat_threshold=0.78)

    bm_c = bmesh.new()
    build_cave_shell(bm_c, n_arc=12, n_dep=4, detail=0.0, add_floor=True)
    col_obj = finalize_glacial_mesh("IceCavePortal-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 7: HERO PROP — GIANT PREHISTORIC STAG / REINDEER REMAINS & ANTLERS
# ==============================================================================

def build_hero_stag_remains(col, mats):
    # mats = [m_bone, m_snow, m_ice]
    bm = bmesh.new()

    # Subtle buried rocky/frosted skull-bed chunks instead of a flat saucer disc!
    add_faceted_chunk(bm, (-0.35,  0.6, -0.35), (0.95, 1.25, 0.52), subs=1, jitter=0.25, seed=701, mat_idx=1)
    add_faceted_chunk(bm, ( 0.45,  1.2, -0.38), (0.85, 1.10, 0.48), subs=1, jitter=0.25, seed=702, mat_idx=2)

    # Half-buried curved spine & weathered ribcage behind skull (+Y)
    spine_pts = [
        Vector((0.0, -0.2, 0.55)),
        Vector((0.12, 0.85, 0.62)),
        Vector((0.28, 1.95, 0.48)),
        Vector((0.18, 2.95, 0.25)),
    ]
    for i in range(len(spine_pts) - 1):
        add_tapered_limb(bm, spine_pts[i], spine_pts[i + 1], 0.16, 0.13, segs=5, mat_idx=0, cap_ends=True)

    for i in range(6):
        t = i / 5.0
        cy = lerp(0.45, 2.45, t)
        cx = lerp(0.08, 0.24, t)
        cz = lerp(0.58, 0.32, t)
        rw = lerp(1.05, 0.62, abs(t - 0.35))
        rh = lerp(1.38, 0.78, abs(t - 0.35))
        for side in (-1.0, 1.0):
            p0 = Vector((cx + side * 0.10, cy, cz))
            p1 = Vector((cx + side * rw, cy - 0.12, cz + rh * 0.62))
            p2 = Vector((cx + side * (rw * 0.62), cy - 0.22, cz + rh))
            add_tapered_limb(bm, p0, p1, 0.085, 0.065, segs=4, mat_idx=0)
            add_tapered_limb(bm, p1, p2, 0.065, 0.025, segs=4, mat_idx=0, cap_ends=True)

    # Dramatic Megaloceros / Reindeer Skull propped up on snowdrift facing -Y!
    skull_base = Vector((-0.05, -0.65, 0.82))
    # Cranium + elongated tapered snout + jaw ridge
    add_faceted_chunk(bm, skull_base, (0.48, 0.56, 0.44), subs=2, jitter=0.14, seed=710, mat_idx=0)
    add_tapered_limb(bm, skull_base + Vector((0.0, -0.25, -0.05)), skull_base + Vector((0.0, -1.25, -0.35)), 0.32, 0.13, segs=6, mat_idx=0, cap_ends=True)

    # Sweeping Monumental Branched Antlers (~4.6m wingspan — iconic dark-vs-light silhouette!)
    for side in (-1.0, 1.0):
        a0 = skull_base + Vector((side * 0.26, -0.02, 0.34))
        a1 = a0 + Vector((side * 0.85,  0.18, 0.78))
        a2 = a1 + Vector((side * 0.95,  0.42, 0.72))
        a3 = a2 + Vector((side * 0.52,  0.30, 0.68))
        # Main sweeping beam
        add_tapered_limb(bm, a0, a1, 0.13, 0.10, segs=6, mat_idx=0)
        add_tapered_limb(bm, a1, a2, 0.10, 0.075, segs=5, mat_idx=0)
        add_tapered_limb(bm, a2, a3, 0.075, 0.022, segs=5, mat_idx=0, cap_ends=True)
        # Forward brow tine (curves toward -Y)
        b_tip = a0 + Vector((side * 0.55, -0.82, 0.55))
        add_tapered_limb(bm, a0.lerp(a1, 0.32), b_tip, 0.08, 0.02, segs=5, mat_idx=0, cap_ends=True)
        # Mid vertical royal tines (catching backlight!)
        t1_base = a1.lerp(a2, 0.20)
        add_tapered_limb(bm, t1_base, t1_base + Vector((side * 0.18, -0.25, 0.95)), 0.075, 0.018, segs=5, mat_idx=0, cap_ends=True)
        t2_base = a1.lerp(a2, 0.65)
        add_tapered_limb(bm, t2_base, t2_base + Vector((side * 0.30, -0.10, 0.92)), 0.068, 0.018, segs=5, mat_idx=0, cap_ends=True)
        t3_base = a2.lerp(a3, 0.42)
        add_tapered_limb(bm, t3_base, t3_base + Vector((side * 0.15,  0.22, 0.72)), 0.055, 0.015, segs=4, mat_idx=0, cap_ends=True)

    def stag_vcol(co, n):
        ao = lerp(0.58, 1.0, smoothstep(-0.1, 1.4, co.z))
        frost = smoothstep(0.55, 0.92, n.z) * 0.32
        col = lerp3((0.88, 0.84, 0.76), (0.94, 0.97, 1.0), frost)
        return (col[0] * ao, col[1] * ao, col[2] * ao, 1.0)

    vis_obj = finalize_glacial_mesh("HeroStagRemains", bm, mats, col, uv_scale=0.38, color_fn=stag_vcol, flat_threshold=0.55)

    bm_c = bmesh.new()
    add_faceted_chunk(bm_c, (0.0, 0.5, 0.75), (1.9, 2.2, 1.1), subs=1, jitter=0.05, seed=799, mat_idx=0)
    col_obj = finalize_glacial_mesh("HeroStagRemains-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# PIECE 8: HERO PROP — TALL GAUNT WIND-BENT SUB-ARCTIC SNOW PINE
# ==============================================================================

def _add_uv_card(bm, uv_layer, center, rot_euler, w, h, mat_idx=1):
    rot_m = rot_euler.to_matrix()
    hw, hh = w * 0.5, h * 0.5
    corners = [Vector((-hw, 0, -hh)), Vector((hw, 0, -hh)), Vector((hw, 0, hh)), Vector((-hw, 0, hh))]
    vs = [bm.verts.new(center + rot_m @ c) for c in corners]
    f = bm.faces.new(vs)
    f.material_index = mat_idx
    for loop, uv in zip(f.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
        loop[uv_layer].uv = uv


def build_hero_windbent_pine(col, mats):
    # mats = [m_bark, m_snow_leaf_alpha]
    rng = random.Random(808)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    h_tot = 13.8
    # Tall crooked wind-swept trunk leaning slightly toward +X (away from north glacial gale)
    trunk_pts = [
        Vector((0.0,   0.0, -0.8)),
        Vector((0.18, -0.08, 2.8)),
        Vector((0.62,  0.12, 6.2)),
        Vector((1.25, -0.05, 9.8)),
        Vector((1.65,  0.10, h_tot)),
    ]
    rads = [0.46, 0.34, 0.25, 0.14, 0.04]
    for i in range(len(trunk_pts) - 1):
        add_tapered_limb(bm, trunk_pts[i], trunk_pts[i + 1], rads[i], rads[i + 1], segs=6, mat_idx=0)
    # Gnarled bare lower snag branches (classic moody dark silhouette!)
    add_tapered_limb(bm, trunk_pts[1] + Vector((0, 0, 0.6)), trunk_pts[1] + Vector((1.7, -0.6, 0.2)), 0.11, 0.02, segs=4, mat_idx=0)
    add_tapered_limb(bm, trunk_pts[1] + Vector((0, 0, 1.8)), trunk_pts[1] + Vector((-1.3, 0.7, 1.4)), 0.09, 0.02, segs=4, mat_idx=0)

    # Set bark UVs before adding leaf cards (which write explicit 0..1 UVs)
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (math.atan2(co.y, co.x) / math.tau + 0.5, co.z * 0.35)

    # 6 sparse, wind-flagged tiers of drooping snow-laden conifer boughs on upper 65% of trunk
    tiers = 6
    for ti in range(tiers):
        ft = ti / float(tiers - 1)
        idx_f = lerp(1.6, 3.9, ft)
        i0 = min(int(idx_f), len(trunk_pts) - 2)
        center = trunk_pts[i0].lerp(trunk_pts[i0 + 1], idx_f - i0)
        bough_rad = lerp(2.65, 0.75, ft ** 0.85)
        n_cards = 5 if ti < 4 else 4
        for ci in range(n_cards):
            # Bias boughs slightly downwind (+X) for authentic windswept silhouette!
            ang = math.tau * ci / n_cards + ti * 0.72 + rng.uniform(-0.22, 0.22)
            wind_stretch = 1.28 if math.cos(ang) > 0.0 else 0.78
            r_eff = bough_rad * wind_stretch
            pos = center + Vector((math.cos(ang) * r_eff * 0.55, math.sin(ang) * r_eff * 0.55, -0.22))
            cw = r_eff * rng.uniform(1.08, 1.32)
            ch = cw * 0.90
            _add_uv_card(bm, uv_layer, pos, Euler((math.radians(64.0 + rng.uniform(-8, 8)), 0.0, ang + math.pi * 0.5), 'XYZ'), cw, ch, mat_idx=1)
            _add_uv_card(bm, uv_layer, pos + Vector((0, 0, 0.25)), Euler((math.radians(18.0), 0.0, ang), 'XYZ'), cw * 0.80, ch * 0.82, mat_idx=1)
    # Narrow needle spire top
    top = trunk_pts[-1]
    _add_uv_card(bm, uv_layer, top + Vector((0, 0, 0.55)), Euler((0.0, 0.0, 0.4), 'XYZ'), 1.65, 2.35, mat_idx=1)
    _add_uv_card(bm, uv_layer, top + Vector((0, 0, 0.55)), Euler((0.0, 0.0, 1.97), 'XYZ'), 1.65, 2.35, mat_idx=1)

    mesh = bpy.data.meshes.new("HeroWindbentSnowPine")
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    for m in mats:
        mesh.materials.append(m)
    vis_obj = bpy.data.objects.new("HeroWindbentSnowPine", mesh)
    col.objects.link(vis_obj)

    # Trunk-only `-colonly` collider so player walks freely under high branches!
    bm_c = bmesh.new()
    add_tapered_limb(bm_c, (0.0, 0.0, -0.8), (1.1, 0.0, 8.5), 0.48, 0.24, segs=6, cap_ends=True)
    col_obj = finalize_glacial_mesh("HeroWindbentSnowPine-colonly", bm_c, [], col, is_collider=True)
    return vis_obj, col_obj


# ==============================================================================
# BUILD ALL PIECES, EXPORT INDIVIDUAL GLBs & RENDER KIT SHOWCASE
# ==============================================================================

def build_kit():
    clear_scene()
    scene = bpy.context.scene
    col = bpy.data.collections.new("Kit_Ice_Glacier")
    scene.collection.children.link(col)

    m_ice = make_kit_mat("Mat_Glacier_Ice", "glacier_ice", size=256, seed=101, roughness=0.34, specular=0.48, use_vcol=True)
    m_snow = make_kit_mat("Mat_Glacier_Snow", "glacier_snow", size=128, seed=102, roughness=0.94, specular=0.05, use_vcol=True)
    m_rock = make_kit_mat("Mat_Glacier_Rock", "frost_rock", size=128, seed=103, roughness=0.92, specular=0.08, use_vcol=True)
    m_bone = make_kit_mat("Mat_Glacier_Bone", "bone", size=128, seed=104, roughness=0.90, specular=0.06, use_vcol=True)
    m_bark = make_kit_mat("Mat_Glacier_Bark", "bark", size=128, seed=105, roughness=0.94, specular=0.02, use_vcol=False)
    m_leaf = make_kit_mat("Mat_Glacier_Leaf_Alpha", "snow_pine_leaf", size=128, seed=106, roughness=0.90, specular=0.0, use_vcol=False, alpha_clip=True)

    pieces = []

    p1 = build_glacier_wall("IceWallOverhang", col, [m_ice, m_snow], width=16.0, depth=10.5, height=26.0, overhang=5.8, seed=1.3, sheer=False)
    pieces.append(("ice_wall_overhang", p1, (-30.0, 12.0, 0.0)))

    p2 = build_glacier_wall("IceWallSheer", col, [m_ice, m_snow], width=18.0, depth=10.0, height=28.0, overhang=0.0, seed=5.7, sheer=True)
    pieces.append(("ice_wall_sheer", p2, (-6.0, 12.0, 0.0)))

    p3 = build_ice_arch_gate(col, [m_ice, m_snow])
    pieces.append(("ice_arch_gate", p3, (22.0, 12.0, 0.0)))

    p4 = build_ice_pillar_spire(col, [m_ice, m_snow])
    pieces.append(("ice_pillar_spire", p4, (-30.0, -14.0, 0.0)))

    p5 = build_ice_boulder_cluster(col, [m_ice, m_snow, m_rock])
    pieces.append(("ice_boulder_cluster", p5, (-16.0, -14.0, 0.0)))

    p6 = build_ice_cave_portal(col, [m_ice, m_snow])
    pieces.append(("ice_cave_portal", p6, (6.0, -16.0, 0.0)))

    p7 = build_hero_stag_remains(col, [m_bone, m_snow, m_ice])
    pieces.append(("hero_stag_remains", p7, (25.0, -16.0, 0.0)))

    p8 = build_hero_windbent_pine(col, [m_bark, m_leaf])
    pieces.append(("hero_windbent_snow_pine", p8, (35.0, -14.0, 0.0)))

    # Export each piece at world origin (Visual Mesh + `-colonly` Collider Mesh together!)
    for fname, (vis_obj, col_obj), showcase_loc in pieces:
        vis_obj.location = (0.0, 0.0, 0.0)
        col_obj.location = (0.0, 0.0, 0.0)
        bpy.ops.object.select_all(action='DESELECT')
        vis_obj.select_set(True)
        col_obj.select_set(True)
        bpy.context.view_layer.objects.active = vis_obj

        out_glb = os.path.join(EXPORT_DIR, f"{fname}.glb")
        bpy.ops.export_scene.gltf(
            filepath=out_glb,
            use_selection=True,
            export_format='GLB',
            export_yup=True,
        )
        shutil.copy2(out_glb, os.path.join(GODOT_KIT_DIR, f"{fname}.glb"))

        # Arrange for clean showcase preview (hide collider in render!)
        vis_obj.location = showcase_loc
        col_obj.location = showcase_loc
        col_obj.hide_render = True
        col_obj.hide_viewport = True

    # Render showcase preview into renders/preview_kit_ice_glacier.png
    bm_g = bmesh.new()
    bmesh.ops.create_grid(bm_g, x_segments=1, y_segments=1, size=90.0)
    floor_obj = finalize_glacial_mesh("Preview_Floor", bm_g, [m_snow], col, uv_scale=0.1,
                                      color_fn=lambda co, n: (0.68, 0.78, 0.88, 1.0))
    floor_obj.location = (4.0, 0.0, -0.05)

    cam_d = bpy.data.cameras.new("Kit_Cam")
    cam_d.lens = 28.0
    cam_d.clip_end = 1000.0
    cam_o = bpy.data.objects.new("Kit_Cam", cam_d)
    scene.collection.objects.link(cam_o)
    cam_o.location = (4.0, -68.0, 26.0)
    cam_o.rotation_euler = (Vector((4.0, 0.0, 9.0)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam_o

    sun_d = bpy.data.lights.new("Glacier_Sun", type='SUN')
    sun_d.energy = 3.5
    sun_d.color = (0.90, 0.96, 1.0)
    sun_o = bpy.data.objects.new("Glacier_Sun", sun_d)
    scene.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(48.0), math.radians(15.0), math.radians(-42.0)), 'XYZ')

    world = bpy.data.worlds.new("Glacier_World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.58, 0.74, 0.88, 1.0)
        bg.inputs["Strength"].default_value = 0.85

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = RENDER_PATH
    bpy.ops.render.render(write_still=True)

    print(f"KIT ICE GLACIER GENERATED ({len(pieces)} pieces with -colonly colliders) -> {GODOT_KIT_DIR}")


if __name__ == "__main__":
    build_kit()
