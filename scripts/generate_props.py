import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL (OROS) PREHISTORIC PROP LIBRARY
# Authentic PS1 look:
#   - Procedural 64x64 dithered pixel textures (Closest / Nearest filtering, packed)
#   - Matte non-PBR surfaces (Specular = 0.0, Roughness = 0.96)
#   - Baked Vertex Colors (PS1 Gouraud shading: dark bases/undersides, warm sunlit tips)
#   - Low-poly faceted silhouettes (bottom-center origins at Z = 0.0)
#   - Exports individual Godot-ready .glb files + primal_props.blend + preview_props.png
# ==============================================================================

OUTPUT_DIR = r"D:\UIT\NamBonUIT\primalps1"
BLEND_PATH = os.path.join(OUTPUT_DIR, "blender", "primal_props.blend")
EXPORT_DIR = os.path.join(OUTPUT_DIR, "exports", "props")
RENDER_PATH = os.path.join(OUTPUT_DIR, "renders", "preview_props.png")

os.makedirs(os.path.dirname(BLEND_PATH), exist_ok=True)
os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(os.path.dirname(RENDER_PATH), exist_ok=True)

# 4x4 Bayer ordered dithering matrix (authentic PS1 15-bit color feel)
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
    """Apply subtle 4x4 Bayer dithering and PS1 color quantization."""
    d = (BAYER_4X4[y & 3][x & 3] / 16.0 - 0.5) / levels
    return clamp01(round((c + d) * levels) / levels)


def _make_periodic_noise_grid(rng, gsize):
    return [[rng.random() for _ in range(gsize)] for _ in range(gsize)]


def _sample_periodic_grid(grid, gsize, u, v):
    fx = (u % 1.0) * gsize
    fy = (v % 1.0) * gsize
    x0, y0 = int(fx) % gsize, int(fy) % gsize
    x1, y1 = (x0 + 1) % gsize, (y0 + 1) % gsize
    tx, ty = fx - math.floor(fx), fy - math.floor(fy)
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    a = grid[y0][x0] * (1.0 - tx) + grid[y0][x1] * tx
    b = grid[y1][x0] * (1.0 - tx) + grid[y1][x1] * tx
    return a * (1.0 - ty) + b * ty


def make_granite_rock_image(name, dark_rgb, mid_rgb, light_rgb, dust_rgb, size=256, seed=21):
    """Smooth high-contrast organic granite texture (ZERO Bayer caro, ZERO sinusoidal grid!)."""
    if name in bpy.data.images:
        return bpy.data.images[name]

    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)

    g8 = _make_periodic_noise_grid(rng, 8)
    g16 = _make_periodic_noise_grid(rng, 16)
    g32 = _make_periodic_noise_grid(rng, 32)
    g64 = _make_periodic_noise_grid(rng, 64)

    for y in range(size):
        v = y / size
        for x in range(size):
            u = x / size
            n1 = _sample_periodic_grid(g8, 8, u, v)
            n2 = _sample_periodic_grid(g16, 16, u, v)
            n3 = _sample_periodic_grid(g32, 32, u, v)
            n4 = _sample_periodic_grid(g64, 64, u, v)
            # Domain-warped organic rock mottling & natural fracture veins (no horizontal/vertical lines!)
            wu = u + (n1 - 0.5) * 0.24 + (n2 - 0.5) * 0.10
            wv = v + (n2 - 0.5) * 0.24 - (n1 - 0.5) * 0.10
            nw = _sample_periodic_grid(g16, 16, wu, wv)
            nv = _sample_periodic_grid(g32, 32, wu * 1.7 + 0.31, wv * 1.7 - 0.19)

            fbm = n1 * 0.34 + n2 * 0.26 + n3 * 0.22 + n4 * 0.18
            # Subtle organic dark mineral seams where ridged noise pinches
            ridge_a = abs(nw - 0.5) * 2.0
            ridge_b = abs(nv - 0.5) * 2.0
            crack = 1.0
            if ridge_a < 0.065:
                crack = min(crack, 0.58 + (ridge_a / 0.065) * 0.42)
            if ridge_b < 0.045:
                crack = min(crack, 0.68 + (ridge_b / 0.045) * 0.32)

            # Fine gritty granite grain & pale mineral quartz flecks
            grit = rng.uniform(-0.075, 0.075)
            t = clamp01(fbm * 0.78 + nw * 0.22 + grit)
            if t < 0.5:
                k = t * 2.0
                r = dark_rgb[0] * (1.0 - k) + mid_rgb[0] * k
                g = dark_rgb[1] * (1.0 - k) + mid_rgb[1] * k
                b = dark_rgb[2] * (1.0 - k) + mid_rgb[2] * k
            else:
                k = (t - 0.5) * 2.0
                r = mid_rgb[0] * (1.0 - k) + light_rgb[0] * k
                g = mid_rgb[1] * (1.0 - k) + light_rgb[1] * k
                b = mid_rgb[2] * (1.0 - k) + light_rgb[2] * k

            # Scattered mineral quartz / dust specks (authentic gritty rock reference feel!)
            speck = rng.random()
            if speck > 0.986 and n3 > 0.42:
                mix_s = rng.uniform(0.45, 0.85)
                r = r * (1.0 - mix_s) + dust_rgb[0] * mix_s
                g = g * (1.0 - mix_s) + dust_rgb[1] * mix_s
                b = b * (1.0 - mix_s) + dust_rgb[2] * mix_s
            elif speck < 0.025:
                r *= 0.62
                g *= 0.60
                b *= 0.58

            r = clamp01(r * crack)
            g = clamp01(g * crack)
            b = clamp01(b * crack)

            idx = (y * size + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0

    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_rock_mat(name, dark_rgb, mid_rgb, light_rgb, dust_rgb, seed=21, roughness=0.90, specular=0.14,
                  emission_color=None, emission_strength=0.0):
    """Crisp Linear-filtered granite rock material without Bayer dithering or checkerboard grid."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_granite_rock_image(f"Tex_{name}", dark_rgb, mid_rgb, light_rgb, dust_rgb, size=256, seed=seed)
    tex_node = nodes.new("ShaderNodeTexImage")
    tex_node.image = img
    tex_node.interpolation = 'Linear'
    tex_node.location = (-540, 260)

    vcol = nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    vcol.location = (-540, 40)

    mix = nodes.new("ShaderNodeMix")
    mix.data_type = 'RGBA'
    mix.blend_type = 'MULTIPLY'
    mix.inputs["Factor"].default_value = 1.0
    mix.location = (-260, 200)
    links.new(tex_node.outputs["Color"], mix.inputs["A"])
    links.new(vcol.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    if emission_color and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_ps1_pixel_image(name, base_rgb, dark_rgb, light_rgb, pattern="grain", size=64, seed=1):
    """Generate a packed 64x64 procedural PS1 pixel texture."""
    if name in bpy.data.images:
        return bpy.data.images[name]

    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)

    # Pre-generate tileable coarse noise grid (16x16) for organic clumping
    coarse = [[rng.random() for _ in range(16)] for _ in range(16)]

    def sample_coarse(u, v):
        x0 = int(u) % 16
        y0 = int(v) % 16
        x1 = (x0 + 1) % 16
        y1 = (y0 + 1) % 16
        fx = u - math.floor(u)
        fy = v - math.floor(v)
        a = coarse[y0][x0] * (1 - fx) + coarse[y0][x1] * fx
        b = coarse[y1][x0] * (1 - fx) + coarse[y1][x1] * fx
        return a * (1 - fy) + b * fy

    for y in range(size):
        for x in range(size):
            u = x / size
            v = y / size
            c_n = sample_coarse(u * 16.0, v * 16.0)
            hi = rng.uniform(-0.14, 0.14)

            if pattern == "bark":
                # Vertical furrowed bark streaks + cracks
                streak = math.sin(u * math.pi * 16.0 + c_n * 3.0) * 0.35 + c_n * 0.45 + hi
                t = clamp01(0.5 + streak)
            elif pattern == "pine":
                # Diagonal hanging conifer needle clusters
                diag = math.sin((u * 12.0 + v * 6.0) * math.pi + c_n * 4.0) * 0.25
                droop = math.cos((u * 18.0 - v * 10.0) * math.pi) * 0.20
                t = clamp01(0.48 + diag + droop + (c_n - 0.5) * 0.5 + hi)
            elif pattern == "snow_pine":
                # Frosted pine: snow patches near top/clumps, dark pine underneath
                frost = 1.0 if (v > 0.45 and c_n + hi > 0.42) or (v > 0.72 and c_n > 0.28) else 0.0
                if frost > 0.5:
                    t = 0.88 + hi * 0.5
                else:
                    t = clamp01(0.28 + c_n * 0.32 + hi)
            elif pattern == "rock":
                # Craggy strata & mossy crevices
                strata = math.sin(v * math.pi * 10.0 + c_n * 4.5) * 0.30
                cracks = -0.35 if abs(math.sin(u * math.pi * 8.0 + c_n * 5.0)) > 0.92 else 0.0
                t = clamp01(0.48 + strata + cracks + (c_n - 0.5) * 0.5 + hi)
            elif pattern == "logs_ember":
                # Horizontal stacked charred pyre logs with glowing ember seams
                band = (y % 8) / 8.0
                if band < 0.18 and c_n > 0.38:
                    t = 0.96  # ember crack!
                else:
                    t = clamp01(0.25 + band * 0.35 + (c_n - 0.5) * 0.35 + hi)
            elif pattern == "hide":
                # Stretched animal pelt with stitched dark bands
                stitch = -0.25 if (x % 16 == 0 or y % 16 == 0) else 0.0
                t = clamp01(0.5 + (c_n - 0.5) * 0.55 + stitch + hi)
            elif pattern == "foliage":
                # Mottled dry prehistoric fern/leaf texture
                t = clamp01(0.45 + (c_n - 0.5) * 0.7 + hi * 1.2)
            elif pattern == "bone":
                # Weathered ivory bone with subtle cracks
                crack = -0.30 if (c_n < 0.16) else 0.0
                t = clamp01(0.62 + (c_n - 0.5) * 0.4 + crack + hi * 0.6)
            else:
                t = clamp01(0.5 + (c_n - 0.5) * 0.65 + hi)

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
                 seed=1, roughness=0.96, emission_color=None, emission_strength=0.0,
                 use_vertex_color=True, uv_scale=1.0):
    """
    Create a Godot/glTF-compatible PS1 material:
      - 64x64 Closest-filtered packed pixel texture
      - Multiplied by Color Attribute ('Col') for PS1 Gouraud vertex shading
      - Specular = 0.0, Roughness = 0.96 (matte retro look)
    """
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    if dark_rgb is None:
        dark_rgb = tuple(c * 0.55 for c in base_rgb)
    if light_rgb is None:
        light_rgb = tuple(min(1.0, c * 1.38 + 0.03) for c in base_rgb)

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_ps1_pixel_image(f"Tex_{name}", base_rgb, dark_rgb, light_rgb, pattern=pattern, size=64, seed=seed)

    tex_node = nodes.new("ShaderNodeTexImage")
    tex_node.image = img
    tex_node.interpolation = 'Closest'  # Authentic crisp PS1 nearest-neighbor pixels!
    tex_node.location = (-540, 260)

    if abs(uv_scale - 1.0) > 1e-4:
        uv_node = nodes.new("ShaderNodeTexCoord")
        uv_node.location = (-920, 260)
        map_node = nodes.new("ShaderNodeMapping")
        map_node.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        map_node.location = (-730, 260)
        links.new(uv_node.outputs["UV"], map_node.inputs["Vector"])
        links.new(map_node.outputs["Vector"], tex_node.inputs["Vector"])

    if use_vertex_color:
        vcol = nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        vcol.location = (-540, 40)

        mix = nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = 1.0
        mix.location = (-260, 200)
        links.new(tex_node.outputs["Color"], mix.inputs["A"])
        links.new(vcol.outputs["Color"], mix.inputs["B"])
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0

    if emission_color and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def auto_box_uv_and_vertex_ao(bm, uv_density=0.55, ao_bottom=0.52, ao_top=1.08,
                              warm_tint=(1.04, 1.00, 0.94), cool_tint=(0.74, 0.76, 0.84),
                              glow_center=None, glow_radius=0.0, glow_color=(1.25, 0.72, 0.25)):
    """
    Generate clean box-projected UVs (for tiled 64x64 PS1 pixel textures) and bake
    Gouraud vertex shading ('Col' color attribute: cool shadowed base -> warm sunlit top).
    """
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    if not bm.verts:
        return

    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")

    zs = [v.co.z for v in bm.verts]
    z_min = min(zs)
    z_max = max(zs)
    z_span = max(0.05, z_max - z_min)

    for f in bm.faces:
        f.normal_update()
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        # Underside faces get deeper PS1 Gouraud occlusion
        up_factor = clamp01(n.z * 0.5 + 0.5)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_density, co.y * uv_density
            elif ax >= ay:
                u, v = co.y * uv_density, co.z * uv_density
            else:
                u, v = co.x * uv_density, co.z * uv_density
            loop[uv_layer].uv = (u, v)

            h_t = clamp01((co.z - z_min) / z_span)
            shade = ao_bottom + (ao_top - ao_bottom) * (h_t * 0.65 + up_factor * 0.35)
            r = shade * (cool_tint[0] * (1 - h_t) + warm_tint[0] * h_t)
            g = shade * (cool_tint[1] * (1 - h_t) + warm_tint[1] * h_t)
            b = shade * (cool_tint[2] * (1 - h_t) + warm_tint[2] * h_t)

            if glow_center is not None and glow_radius > 0.0:
                d = (co - Vector(glow_center)).length
                if d < glow_radius:
                    gt = (1.0 - d / glow_radius) ** 1.5
                    r = min(1.0, r * (1 - gt) + glow_color[0] * gt)
                    g = min(1.0, g * (1 - gt) + glow_color[1] * gt)
                    b = min(1.0, b * (1 - gt) + glow_color[2] * gt)

            loop[col_layer] = (clamp01(r), clamp01(g), clamp01(b), 1.0)


def create_mesh_obj(name, bm, mats, collection, uv_density=0.55, ao_bottom=0.52, ao_top=1.08,
                    glow_center=None, glow_radius=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    auto_box_uv_and_vertex_ao(bm, uv_density=uv_density, ao_bottom=ao_bottom, ao_top=ao_top,
                              glow_center=glow_center, glow_radius=glow_radius)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    for p in mesh.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    for m in mats:
        obj.data.materials.append(m)
    return obj


def add_tapered_cylinder(bm, p0, p1, r0, r1, segs=6, mat_idx=0, cap_ends=True):
    p0 = Vector(p0)
    p1 = Vector(p1)
    axis = p1 - p0
    length = axis.length
    if length < 1e-5:
        return
    z_dir = axis.normalized()
    up = Vector((0, 0, 1)) if abs(z_dir.z) < 0.95 else Vector((1, 0, 0))
    x_dir = up.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    ring0, ring1 = [], []
    for i in range(segs):
        ang = 2.0 * math.pi * i / segs
        ca, sa = math.cos(ang), math.sin(ang)
        ring0.append(bm.verts.new(p0 + (x_dir * ca + y_dir * sa) * r0))
        ring1.append(bm.verts.new(p1 + (x_dir * ca + y_dir * sa) * r1))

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


def add_cleaved_boulder(bm, center, scale_vec, seed=91, mat_idx=0, num_planes=9, subdivisions=2, flat_top=True, rot_deg=(0, 0, 0)):
    """Build crisp angular cleaved granite boulders (flat chiseled planes, beveled ridges & grounded base)."""
    rng = random.Random(seed)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    verts = ret["verts"]
    # Random cleavage planes slice the rock into authentic fractured stone facets!
    planes = []
    if flat_top:
        # Broad slightly-sloped walkable top plane (exact match to rock reference!)
        tn = Vector((rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18), 1.0)).normalized()
        planes.append((tn, rng.uniform(0.62, 0.74)))
    # Solid flat bottom seat plane so rocks rest heavily in terrain
    planes.append((Vector((0.0, 0.0, -1.0)), rng.uniform(0.62, 0.76)))
    for _ in range(num_planes):
        ang = rng.uniform(0.0, math.tau)
        el = rng.uniform(-0.45, 0.72)
        n = Vector((math.cos(ang) * math.cos(el), math.sin(ang) * math.cos(el), math.sin(el))).normalized()
        planes.append((n, rng.uniform(0.66, 0.90)))

    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    for v in verts:
        p = v.co.copy()
        # Gently push vertices onto cleavage planes for crisp angular planes without losing closed watertight mesh
        for n, d_lim in planes:
            proj = p.dot(n)
            if proj > d_lim:
                p -= n * (proj - d_lim) * 0.88
        # Subtle organic surface facet breakup
        p.x += rng.uniform(-0.04, 0.04)
        p.y += rng.uniform(-0.04, 0.04)
        p.z += rng.uniform(-0.03, 0.03)
        scaled = Vector((p.x * scale_vec[0], p.y * scale_vec[1], p.z * scale_vec[2]))
        v.co = rot_m @ scaled + c

    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx


def add_icosphere_blob(bm, center, scale_vec, subdivisions=1, jitter=0.16, seed=0, mat_idx=0, rot_deg=(0, 0, 0)):
    rng = random.Random(seed)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    verts = ret["verts"]
    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    for v in verts:
        s = Vector((
            v.co.x * scale_vec[0] * (1.0 + rng.uniform(-jitter, jitter)),
            v.co.y * scale_vec[1] * (1.0 + rng.uniform(-jitter, jitter)),
            v.co.z * scale_vec[2] * (1.0 + rng.uniform(-jitter, jitter)),
        ))
        v.co = rot_m @ s + c
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx


def add_ragged_conifer_tier(bm, center_xy, z_bottom, z_top, r_outer, spikes=7, droop=0.55,
                            seed=0, mat_top=1, mat_bot=2, snow_chance=0.0, mat_snow=3):
    """
    Build a Far Cry Primal drooping, spiky prehistoric conifer skirt (star-notched
    outer boughs dipping downward rather than a smooth cartoon cone).
    """
    rng = random.Random(seed)
    cx, cy = center_xy
    ring = []
    n_pts = spikes * 2
    for i in range(n_pts):
        ang = 2.0 * math.pi * i / n_pts + rng.uniform(-0.08, 0.08)
        is_tip = (i % 2 == 0)
        if is_tip:
            r = r_outer * rng.uniform(0.88, 1.18)
            z = z_bottom - droop * rng.uniform(0.65, 1.35)
        else:
            r = r_outer * rng.uniform(0.46, 0.64)
            z = z_bottom + droop * rng.uniform(0.05, 0.30)
        ring.append(bm.verts.new((cx + math.cos(ang) * r, cy + math.sin(ang) * r, z)))

    apex = bm.verts.new((cx + rng.uniform(-0.10, 0.10), cy + rng.uniform(-0.10, 0.10), z_top))
    under = bm.verts.new((cx, cy, z_bottom + 0.18))

    for i in range(n_pts):
        ni = (i + 1) % n_pts
        f_top = bm.faces.new((ring[i], ring[ni], apex))
        if snow_chance > 0.0 and rng.random() < snow_chance:
            f_top.material_index = mat_snow
        else:
            f_top.material_index = mat_top
        f_bot = bm.faces.new((ring[ni], ring[i], under))
        f_bot.material_index = mat_bot


def build_all_props():
    clear_scene()
    scene = bpy.context.scene

    # --- FAR CRY PRIMAL x PS1 PIXELATED MATERIAL PALETTE ---
    # Warm ancient bark & mossy pine boughs (matching Far Cry Primal golden-hour Oros)
    m_bark        = make_ps1_mat("PS1_Bark_Redwood",  (0.20, 0.11, 0.065), (0.09, 0.05, 0.03), (0.32, 0.18, 0.10), pattern="bark", seed=10)
    m_bark_char   = make_ps1_mat("PS1_Bark_Charred",  (0.14, 0.085, 0.055),(0.05, 0.03, 0.02), (0.26, 0.15, 0.09), pattern="bark", seed=11)
    m_pine_olive  = make_ps1_mat("PS1_Pine_Oros",     (0.16, 0.19, 0.075), (0.06, 0.08, 0.035),(0.30, 0.31, 0.12), pattern="pine", seed=12)
    m_pine_deep   = make_ps1_mat("PS1_Pine_Shadow",   (0.08, 0.11, 0.055), (0.035,0.05, 0.025),(0.14, 0.18, 0.08), pattern="pine", seed=13)
    m_pine_gold   = make_ps1_mat("PS1_Pine_Golden",   (0.28, 0.25, 0.095), (0.12, 0.12, 0.045),(0.45, 0.37, 0.14), pattern="pine", seed=14)
    m_pine_frost  = make_ps1_mat("PS1_Pine_Frosted",  (0.24, 0.28, 0.24),  (0.07, 0.10, 0.08), (0.76, 0.80, 0.84), pattern="snow_pine", seed=15)
    m_snow        = make_ps1_mat("PS1_Snow_Alpine",   (0.76, 0.79, 0.84),  (0.50, 0.56, 0.66), (0.90, 0.90, 0.92), pattern="grain", seed=16)

    m_leaf_warm   = make_ps1_mat("PS1_Leaf_Ochre",    (0.32, 0.22, 0.075), (0.15, 0.10, 0.035),(0.48, 0.33, 0.11), pattern="foliage", seed=17)
    m_leaf_moss   = make_ps1_mat("PS1_Leaf_Moss",     (0.18, 0.23, 0.085), (0.08, 0.11, 0.04), (0.31, 0.34, 0.13), pattern="foliage", seed=18)

    m_grass_dry   = make_ps1_mat("PS1_Fern_Oros",     (0.24, 0.22, 0.085), (0.10, 0.11, 0.04), (0.42, 0.33, 0.13), pattern="foliage", seed=19)
    m_flower_purp = make_ps1_mat("PS1_Wildflower",    (0.30, 0.20, 0.44),  (0.14, 0.10, 0.22), (0.50, 0.36, 0.68), pattern="foliage", seed=20)

    # Rich organic dark earthy brown-charcoal granite rocks (matches user reference, ZERO Bayer caro!)
    m_rock_cliff  = make_rock_mat("PS1_Rock_Oros",     (0.11, 0.09, 0.08), (0.28, 0.23, 0.19), (0.48, 0.40, 0.33), (0.72, 0.65, 0.56), seed=21, roughness=0.90, specular=0.14)
    m_rock_moss   = make_rock_mat("PS1_Rock_Mossy",    (0.10, 0.10, 0.07), (0.25, 0.24, 0.17), (0.44, 0.40, 0.29), (0.66, 0.61, 0.48), seed=22, roughness=0.92, specular=0.12)
    m_rock_loot   = make_rock_mat("PS1_Loot_Flint",    (0.24, 0.22, 0.20), (0.46, 0.43, 0.39), (0.68, 0.64, 0.58), (0.86, 0.82, 0.75), seed=23, roughness=0.84, specular=0.18,
                                  emission_color=(0.45, 0.42, 0.36), emission_strength=0.10)
    m_branch_loot = make_ps1_mat("PS1_Loot_Wood",     (0.42, 0.25, 0.12),  (0.22, 0.12, 0.06), (0.60, 0.38, 0.18), pattern="bark", seed=24,
                                 emission_color=(0.44, 0.26, 0.10), emission_strength=0.10)

    m_hide        = make_ps1_mat("PS1_Hide_Wenja",    (0.38, 0.23, 0.12),  (0.18, 0.10, 0.05), (0.56, 0.36, 0.20), pattern="hide", seed=25)
    m_hide_dark   = make_ps1_mat("PS1_Hide_Trim",     (0.22, 0.12, 0.065), (0.10, 0.05, 0.03), (0.34, 0.19, 0.10), pattern="hide", seed=26)
    m_hide_red    = make_ps1_mat("PS1_Banner_Ochre",  (0.42, 0.11, 0.065), (0.20, 0.05, 0.03), (0.62, 0.18, 0.10), pattern="hide", seed=27)
    m_bone        = make_ps1_mat("PS1_Mammoth_Bone",  (0.68, 0.62, 0.50),  (0.38, 0.33, 0.25), (0.86, 0.81, 0.70), pattern="bone", seed=28)
    m_thatch      = make_ps1_mat("PS1_Hut_Thatch",    (0.40, 0.31, 0.14),  (0.20, 0.14, 0.06), (0.58, 0.45, 0.22), pattern="foliage", seed=32)
    m_obsidian    = make_rock_mat("PS1_Obsidian_Dark", (0.04, 0.04, 0.05), (0.11, 0.10, 0.13), (0.25, 0.23, 0.29), (0.48, 0.46, 0.52), seed=33, roughness=0.52, specular=0.38)
    m_deadwood    = make_ps1_mat("PS1_Deadwood_Grey", (0.25, 0.21, 0.17),  (0.11, 0.09, 0.075),(0.38, 0.33, 0.27), pattern="bark", seed=34)
    m_reed        = make_ps1_mat("PS1_Marsh_Reed",    (0.18, 0.27, 0.11),  (0.08, 0.13, 0.05), (0.34, 0.40, 0.16), pattern="foliage", seed=35)
    m_cattail     = make_ps1_mat("PS1_Cattail_Brown", (0.26, 0.14, 0.06),  (0.12, 0.06, 0.03), (0.38, 0.22, 0.10), pattern="bark", seed=36)

    m_pyre_logs   = make_ps1_mat("PS1_Pyre_Logs",     (0.15, 0.068, 0.034),(0.055, 0.026, 0.014),(0.58, 0.22, 0.05), pattern="logs_ember", seed=29,
                                 emission_color=(0.75, 0.20, 0.02), emission_strength=0.14)
    m_ember_bed   = make_ps1_mat("PS1_Ember_Coals",   (0.32, 0.08, 0.02),  (0.06, 0.04, 0.04), (1.0, 0.44, 0.06), pattern="logs_ember", seed=37,
                                 roughness=0.88, emission_color=(1.0, 0.34, 0.04), emission_strength=1.85)
    m_mat_weave   = make_ps1_mat("PS1_Mat_WovenReed", (0.48, 0.37, 0.19),  (0.24, 0.17, 0.08), (0.68, 0.54, 0.30), pattern="hide", seed=38)
    m_fire_core   = make_ps1_mat("PS1_Fire_Core",     (1.0, 0.42, 0.05),   (0.85, 0.20, 0.02), (1.0, 0.72, 0.15), pattern="grain", seed=30,
                                 roughness=0.5, emission_color=(1.0, 0.38, 0.04), emission_strength=4.5, use_vertex_color=False)
    m_fire_tip    = make_ps1_mat("PS1_Fire_Tip",      (1.0, 0.78, 0.18),   (1.0, 0.50, 0.08),  (1.0, 0.94, 0.45), pattern="grain", seed=31,
                                 roughness=0.5, emission_color=(1.0, 0.72, 0.14), emission_strength=3.6, use_vertex_color=False)

    col_props = bpy.data.collections.new("Props_Library")
    scene.collection.children.link(col_props)
    created = []

    # ==========================================================================
    # 1. Tree_Primal_Pine_01 (Towering Far Cry Primal drooping spruce/redwood, ~11m!)
    # ==========================================================================
    bm = bmesh.new()
    # Slightly crooked weathered prehistoric trunk
    add_tapered_cylinder(bm, (0.0, 0.0, 0.0),   (0.18, 0.06, 3.8),  0.42, 0.28, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (0.18, 0.06, 3.6), (-0.08, 0.14, 7.6), 0.28, 0.16, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-0.08, 0.14, 7.4),(0.05, 0.05, 11.2), 0.16, 0.05, segs=5, mat_idx=0)
    # 6 ragged drooping spiky tiers (olive-gold upper, deep shadow underside)
    tiers = [
        ((0.12, 0.06), 2.5,  4.8, 3.05, 7, 0.85, 101, 1, 2),
        ((0.08, 0.08), 4.1,  6.4, 2.70, 7, 0.78, 102, 1, 2),
        ((0.02, 0.11), 5.6,  7.9, 2.30, 7, 0.70, 103, 3, 2),
        ((-0.03,0.12), 7.1,  9.2, 1.85, 6, 0.60, 104, 1, 2),
        ((0.00, 0.09), 8.5, 10.4, 1.35, 6, 0.48, 105, 3, 2),
        ((0.04, 0.06), 9.7, 11.7, 0.82, 5, 0.35, 106, 1, 2),
    ]
    for xy, zb, zt, r, sp, dr, sd, mt, mb in tiers:
        add_ragged_conifer_tier(bm, xy, zb, zt, r, spikes=sp, droop=dr, seed=sd, mat_top=mt, mat_bot=mb)
    obj = create_mesh_obj("Tree_Primal_Pine_01", bm, [m_bark, m_pine_olive, m_pine_deep, m_pine_gold], col_props, uv_density=0.45)
    created.append(("tree_primal_pine_01", obj, (-6.5, 0, 0)))

    # ==========================================================================
    # 2. Tree_Primal_Pine_02 (Windswept crooked tall cedar with bare lower trunk, ~10m)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0.0, 0.0, 0.0),    (-0.22, -0.08, 4.2), 0.38, 0.24, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (-0.22, -0.08, 4.0),(0.14, -0.05, 8.2),  0.24, 0.12, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (0.14, -0.05, 8.0), (0.28, 0.02, 10.2),  0.12, 0.04, segs=5, mat_idx=0)
    # Dead lower stub branches (iconic Far Cry Primal old-growth detail!)
    add_tapered_cylinder(bm, (-0.10, -0.04, 2.2), (0.85, 0.35, 1.9),  0.09, 0.03, segs=4, mat_idx=0)
    add_tapered_cylinder(bm, (-0.18, -0.06, 3.1), (-1.05, -0.45, 2.7),0.08, 0.03, segs=4, mat_idx=0)
    tiers2 = [
        ((-0.14, -0.07), 3.6,  5.8, 2.65, 7, 0.82, 111, 3, 2),
        ((-0.02, -0.06), 5.1,  7.2, 2.20, 6, 0.72, 112, 1, 2),
        ((0.08,  -0.05), 6.6,  8.6, 1.72, 6, 0.60, 113, 3, 2),
        ((0.18,  -0.02), 8.0,  9.8, 1.18, 6, 0.45, 114, 1, 2),
        ((0.26,   0.01), 9.1, 10.8, 0.70, 5, 0.30, 115, 3, 2),
    ]
    for xy, zb, zt, r, sp, dr, sd, mt, mb in tiers2:
        add_ragged_conifer_tier(bm, xy, zb, zt, r, spikes=sp, droop=dr, seed=sd, mat_top=mt, mat_bot=mb)
    obj = create_mesh_obj("Tree_Primal_Pine_02", bm, [m_bark, m_pine_olive, m_pine_deep, m_pine_gold], col_props, uv_density=0.45)
    created.append(("tree_primal_pine_02", obj, (0.0, 0, 0)))

    # ==========================================================================
    # 3. Tree_Broadleaf_01 (Ancient gnarled golden-olive Oros oak)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0, 0, 0),      (0.22, 0.08, 2.3),  0.48, 0.30, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (0.22, 0.08, 2.1), (-0.15, 0.14, 4.2), 0.30, 0.16, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (0.14, 0.08, 2.6), (1.35, 0.55, 4.0),  0.19, 0.09, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (0.08, 0.06, 2.9), (-1.20, -0.45, 4.3),0.18, 0.09, segs=5, mat_idx=0)
    add_icosphere_blob(bm, (0.0, 0.15, 5.2),   (2.25, 2.05, 1.45), subdivisions=1, jitter=0.22, seed=21, mat_idx=1)
    add_icosphere_blob(bm, (1.45, 0.55, 4.3),  (1.55, 1.45, 1.15), subdivisions=1, jitter=0.22, seed=22, mat_idx=2)
    add_icosphere_blob(bm, (-1.35, -0.45, 4.5),(1.60, 1.35, 1.10), subdivisions=1, jitter=0.22, seed=23, mat_idx=1)
    obj = create_mesh_obj("Tree_Broadleaf_01", bm, [m_bark, m_leaf_moss, m_leaf_warm], col_props, uv_density=0.50)
    created.append(("tree_broadleaf_01", obj, (6.5, 0, 0)))

    # ==========================================================================
    # 4. Tree_Broadleaf_02 (Wide prehistoric golden autumn-ochre tree)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0, 0, 0),        (-0.15, 0.0, 2.1), 0.52, 0.34, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (-0.15, 0.0, 1.9),(-1.45, 0.40, 3.9), 0.25, 0.11, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-0.15, 0.0, 1.9),(1.35, -0.35, 4.2), 0.25, 0.11, segs=5, mat_idx=0)
    add_icosphere_blob(bm, (-1.55, 0.45, 4.4), (1.85, 1.75, 1.25), subdivisions=1, jitter=0.22, seed=31, mat_idx=2)
    add_icosphere_blob(bm, (1.40, -0.35, 4.8), (1.95, 1.80, 1.35), subdivisions=1, jitter=0.22, seed=32, mat_idx=1)
    add_icosphere_blob(bm, (0.0, 0.1, 5.5),    (1.55, 1.50, 1.10), subdivisions=1, jitter=0.20, seed=33, mat_idx=2)
    obj = create_mesh_obj("Tree_Broadleaf_02", bm, [m_bark, m_leaf_moss, m_leaf_warm], col_props, uv_density=0.50)
    created.append(("tree_broadleaf_02", obj, (13.0, 0, 0)))

    # ==========================================================================
    # 5. Tree_Pine_Snow_01 (Rugged frosted taiga conifer — NOT a white plastic cone!)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0.0, 0.0, 0.0), (0.08, 0.04, 3.0), 0.34, 0.22, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (0.08, 0.04, 2.8),(-0.04, 0.06, 9.4), 0.22, 0.05, segs=5, mat_idx=0)
    stiers1 = [
        ((0.06, 0.04), 2.1, 4.3, 2.60, 7, 0.72, 41, 1, 2, 0.35),
        ((0.03, 0.05), 3.7, 5.9, 2.15, 7, 0.65, 42, 1, 2, 0.45),
        ((0.00, 0.06), 5.2, 7.3, 1.65, 6, 0.55, 43, 3, 2, 0.60),
        ((-0.02,0.06), 6.6, 8.6, 1.15, 6, 0.42, 44, 3, 2, 0.72),
        ((-0.04,0.06), 7.9, 9.8, 0.68, 5, 0.28, 45, 3, 2, 0.85),
    ]
    for xy, zb, zt, r, sp, dr, sd, mt, mb, sc in stiers1:
        add_ragged_conifer_tier(bm, xy, zb, zt, r, spikes=sp, droop=dr, seed=sd,
                                mat_top=mt, mat_bot=mb, snow_chance=sc, mat_snow=3)
    obj = create_mesh_obj("Tree_Pine_Snow_01", bm, [m_bark, m_pine_olive, m_pine_deep, m_pine_frost], col_props, uv_density=0.45)
    created.append(("tree_pine_snow_01", obj, (19.5, 0, 0)))

    # ==========================================================================
    # 6. Tree_Pine_Snow_02 (Heavy northern tundra snow-laden spruce)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0.0, 0.0, 0.0), (0.24, 0.06, 3.0), 0.30, 0.18, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (0.24, 0.06, 2.8),(0.38, 0.10, 8.2), 0.18, 0.04, segs=5, mat_idx=0)
    stiers2 = [
        ((0.18, 0.05), 1.8, 3.8, 2.30, 6, 0.70, 51, 3, 2, 0.50),
        ((0.24, 0.06), 3.3, 5.2, 1.85, 6, 0.60, 52, 3, 2, 0.65),
        ((0.30, 0.08), 4.7, 6.5, 1.40, 6, 0.50, 53, 4, 2, 0.78),
        ((0.35, 0.09), 6.0, 7.6, 0.92, 5, 0.36, 54, 4, 2, 0.90),
        ((0.38, 0.10), 7.1, 8.6, 0.52, 5, 0.24, 55, 4, 2, 1.00),
    ]
    for xy, zb, zt, r, sp, dr, sd, mt, mb, sc in stiers2:
        add_ragged_conifer_tier(bm, xy, zb, zt, r, spikes=sp, droop=dr, seed=sd,
                                mat_top=mt, mat_bot=mb, snow_chance=sc, mat_snow=4)
    obj = create_mesh_obj("Tree_Pine_Snow_02", bm, [m_bark, m_pine_olive, m_pine_deep, m_pine_frost, m_snow], col_props, uv_density=0.45)
    created.append(("tree_pine_snow_02", obj, (25.0, 0, 0)))

    # ==========================================================================
    # 7. Grass_Crossed (Prehistoric golden-olive fern & tall stealth brush)
    # ==========================================================================
    bm = bmesh.new()
    rng_g = random.Random(71)
    for k in range(5):
        angle = k * (math.pi / 5.0) + rng_g.uniform(-0.1, 0.1)
        ca, sa = math.cos(angle), math.sin(angle)
        for bx, bh, bw in ((-0.50, 0.78, 0.26), (0.0, 1.15, 0.32), (0.50, 0.72, 0.25)):
            lean = 1.28
            v0 = bm.verts.new(((bx - bw) * ca, (bx - bw) * sa, 0.0))
            v1 = bm.verts.new(((bx + bw) * ca, (bx + bw) * sa, 0.0))
            v2 = bm.verts.new(((bx * 1.10 + bw * 0.45) * ca, (bx * 1.10 + bw * 0.45) * sa, bh * 0.56))
            v3 = bm.verts.new((bx * lean * ca, bx * lean * sa, bh))
            v4 = bm.verts.new(((bx * 1.10 - bw * 0.45) * ca, (bx * 1.10 - bw * 0.45) * sa, bh * 0.56))
            f1 = bm.faces.new((v0, v1, v2, v4))
            f2 = bm.faces.new((v4, v2, v3))
            f1.material_index = 0
            f2.material_index = 0
    obj = create_mesh_obj("Grass_Crossed", bm, [m_grass_dry], col_props, uv_density=0.9, ao_bottom=0.45, ao_top=1.10)
    created.append(("grass_crossed", obj, (-6.5, -8.5, 0)))

    # ==========================================================================
    # 8. Foliage_Wildflower (Purple-blue alpine ridge flowers + golden brush)
    # ==========================================================================
    bm = bmesh.new()
    rng_f = random.Random(81)
    for i in range(9):
        ang = 2.0 * math.pi * i / 9.0 + rng_f.uniform(-0.2, 0.2)
        dist = rng_f.uniform(0.15, 0.65)
        h = rng_f.uniform(0.55, 0.95)
        px, py = math.cos(ang) * dist, math.sin(ang) * dist
        tx, ty = math.cos(ang) * (dist + 0.25), math.sin(ang) * (dist + 0.25)
        add_tapered_cylinder(bm, (px, py, 0.0), (tx, ty, h * 0.72), 0.045, 0.025, segs=4, mat_idx=0)
        add_icosphere_blob(bm, (tx, ty, h), (0.14, 0.14, 0.20), subdivisions=0, jitter=0.20, seed=82 + i, mat_idx=1)
    obj = create_mesh_obj("Foliage_Wildflower", bm, [m_grass_dry, m_flower_purp], col_props, uv_density=1.2)
    created.append(("foliage_wildflower", obj, (-3.0, -8.5, 0)))

    # ==========================================================================
    # 9. Rock_Cliff_Boulder_01 & 02 (Crisp cleaved flat-planed granite boulders!)
    # ==========================================================================
    bm = bmesh.new()
    add_cleaved_boulder(bm, (0.0, 0.0, 0.88),    (2.35, 1.85, 1.48), seed=91, mat_idx=0, num_planes=10, subdivisions=2, flat_top=True, rot_deg=(3, -5, 12))
    add_cleaved_boulder(bm, (1.55, -0.55, 0.48), (1.35, 1.18, 0.96), seed=92, mat_idx=0, num_planes=8,  subdivisions=2, flat_top=True, rot_deg=(-4, 8, -22))
    add_cleaved_boulder(bm, (-1.35, 0.48, 0.56), (1.22, 1.32, 1.05), seed=93, mat_idx=0, num_planes=8,  subdivisions=2, flat_top=False, rot_deg=(6, 4, 35))
    obj = create_mesh_obj("Rock_Cliff_Boulder_01", bm, [m_rock_cliff], col_props, uv_density=0.28, ao_bottom=0.66, ao_top=1.06)
    created.append(("rock_cliff_boulder_01", obj, (1.5, -8.5, 0)))

    bm = bmesh.new()
    add_cleaved_boulder(bm, (0.0, 0.0, 1.42),    (2.15, 1.65, 2.25), seed=95, mat_idx=0, num_planes=11, subdivisions=2, flat_top=True, rot_deg=(-5, 4, -18))
    add_cleaved_boulder(bm, (-1.22, 0.42, 0.72), (1.42, 1.28, 1.25), seed=96, mat_idx=0, num_planes=8,  subdivisions=2, flat_top=True, rot_deg=(4, -6, 26))
    obj = create_mesh_obj("Rock_Cliff_Boulder_02", bm, [m_rock_cliff], col_props, uv_density=0.26, ao_bottom=0.66, ao_top=1.06)
    created.append(("rock_cliff_boulder_02", obj, (7.0, -8.5, 0)))

    # ==========================================================================
    # 10. Loot_Rock & Loot_Branch (Flint stone & fallen deadwood)
    # ==========================================================================
    bm = bmesh.new()
    add_icosphere_blob(bm, (0, 0, 0.22), (0.36, 0.28, 0.23), subdivisions=1, jitter=0.22, seed=61, mat_idx=0)
    add_icosphere_blob(bm, (0.25, 0.14, 0.13), (0.19, 0.16, 0.14), subdivisions=1, jitter=0.20, seed=62, mat_idx=0)
    obj = create_mesh_obj("Loot_Rock", bm, [m_rock_loot], col_props, uv_density=1.4)
    created.append(("loot_rock", obj, (11.5, -8.5, 0)))

    bm = bmesh.new()
    add_tapered_cylinder(bm, (-0.65, 0.0, 0.08), (0.65, 0.08, 0.10), 0.08, 0.05, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (0.05, 0.03, 0.09), (0.52, -0.28, 0.14), 0.05, 0.025, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-0.18, 0.01, 0.08), (-0.48, 0.24, 0.12), 0.045, 0.02, segs=4, mat_idx=0)
    obj = create_mesh_obj("Loot_Branch", bm, [m_branch_loot], col_props, uv_density=1.2)
    created.append(("loot_branch", obj, (14.0, -8.5, 0)))

    # ==========================================================================
    # 11. POI_Bonfire_Pyre (HERO FAR CRY PRIMAL CONICAL TRIBAL SIGNAL PYRE!)
    #     Stone pedestal + tiered stacked charred logs + protruding top poles + glowing flames
    # ==========================================================================
    bm = bmesh.new()
    # Heavy stone foundation ring & pedestal (matching the screenshot!)
    for i in range(10):
        ang = 2.0 * math.pi * i / 10.0
        add_icosphere_blob(
            bm,
            (math.cos(ang) * 1.75, math.sin(ang) * 1.75, 0.42),
            (0.68, 0.58, 0.52), subdivisions=1, jitter=0.24, seed=300 + i, mat_idx=0
        )
    add_tapered_cylinder(bm, (0, 0, 0.0), (0, 0, 0.95), 1.95, 1.72, segs=9, mat_idx=0)

    # Stacked conical log tiers (7 stepped craggy layers rising to ~4.6m)
    rng_p = random.Random(315)
    for lvl in range(7):
        z0 = 0.85 + lvl * 0.54
        z1 = z0 + 0.58
        r0 = max(0.32, 1.72 - lvl * 0.20)
        r1 = max(0.22, 1.54 - lvl * 0.20)
        # Main stacked log mass
        add_tapered_cylinder(bm, (0, 0, z0), (0, 0, z1), r0, r1, segs=8, mat_idx=1)
        # Protruding horizontal log ends sticking out around each tier
        n_logs = 7 if lvl < 4 else 5
        for j in range(n_logs):
            ang = (2.0 * math.pi * j / n_logs) + lvl * 0.55 + rng_p.uniform(-0.15, 0.15)
            zc = (z0 + z1) * 0.5 + rng_p.uniform(-0.08, 0.08)
            p_in = (math.cos(ang) * (r0 * 0.35), math.sin(ang) * (r0 * 0.35), zc)
            p_out = (math.cos(ang) * (r0 + 0.32 + rng_p.uniform(0.0, 0.24)),
                     math.sin(ang) * (r0 + 0.32 + rng_p.uniform(0.0, 0.24)),
                     zc + rng_p.uniform(-0.08, 0.08))
            add_tapered_cylinder(bm, p_in, p_out, 0.14, 0.10, segs=5, mat_idx=2)

    # Protruding vertical ritual stakes / poles sticking out the top of the pyre!
    for j in range(7):
        ang = 2.0 * math.pi * j / 7.0 + 0.2
        r_top = 0.26 + rng_p.uniform(-0.08, 0.08)
        h_top = 5.3 + rng_p.uniform(0.2, 1.1)
        add_tapered_cylinder(
            bm,
            (math.cos(ang) * r_top, math.sin(ang) * r_top, 3.8),
            (math.cos(ang) * (r_top * 0.7 + rng_p.uniform(-0.15, 0.15)),
             math.sin(ang) * (r_top * 0.7 + rng_p.uniform(-0.15, 0.15)), h_top),
            0.075, 0.025, segs=4, mat_idx=2
        )

    # Glowing red-hot charcoal ember crown nestled inside the stacked pyre logs
    # (Dynamic roaring animated flames, sparks & flickering light are attached live in Godot!)
    add_icosphere_blob(bm, (0.0, 0.0, 4.15), (0.85, 0.85, 0.55), subdivisions=1, jitter=0.24, seed=318, mat_idx=3)
    add_icosphere_blob(bm, (0.0, 0.0, 2.55), (1.28, 1.28, 0.48), subdivisions=1, jitter=0.22, seed=319, mat_idx=3)

    obj = create_mesh_obj(
        "POI_Bonfire_Pyre", bm,
        [m_rock_cliff, m_pyre_logs, m_bark_char, m_ember_bed],
        col_props, uv_density=0.60, ao_bottom=0.52, ao_top=1.05,
        glow_center=(0.0, 0.0, 4.1), glow_radius=2.6
    )
    created.append(("poi_bonfire_pyre", obj, (-1.5, -16.5, 0)))

    # ==========================================================================
    # 12. POI_Bone_Totem (Tribal mammoth-rib & skull trail / camp landmark)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0, 0, 0), (0.06, 0.02, 4.4), 0.16, 0.08, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-1.15, 0.0, 3.0), (1.15, 0.0, 3.1), 0.09, 0.08, segs=5, mat_idx=0)
    # Curved mammoth ribs / horns lashed to crossbeam
    for side in (-1.0, 1.0):
        add_tapered_cylinder(bm, (side * 0.45, 0.0, 3.05), (side * 1.05, -0.15, 3.75), 0.09, 0.06, segs=5, mat_idx=1)
        add_tapered_cylinder(bm, (side * 1.05, -0.15, 3.75), (side * 0.85, -0.25, 4.45), 0.06, 0.015, segs=5, mat_idx=1)
        # Hanging red-ochre hide banner
        v0 = bm.verts.new((side * 0.55, 0.05, 2.98))
        v1 = bm.verts.new((side * 0.95, 0.05, 3.02))
        v2 = bm.verts.new((side * 0.88, 0.12, 1.85))
        v3 = bm.verts.new((side * 0.52, 0.08, 1.65))
        f = bm.faces.new((v0, v1, v2, v3) if side > 0 else (v1, v0, v3, v2))
        f.material_index = 2
    # Bleached animal skull centerpiece
    add_icosphere_blob(bm, (0.0, -0.12, 3.20), (0.34, 0.28, 0.36), subdivisions=1, jitter=0.16, seed=340, mat_idx=1)
    # Stone cairn base
    for i in range(6):
        ang = 2.0 * math.pi * i / 6.0
        add_icosphere_blob(bm, (math.cos(ang) * 0.45, math.sin(ang) * 0.45, 0.20),
                           (0.32, 0.28, 0.24), subdivisions=1, jitter=0.22, seed=350 + i, mat_idx=3)
    obj = create_mesh_obj("POI_Bone_Totem", bm, [m_bark_char, m_bone, m_hide_red, m_rock_cliff], col_props, uv_density=0.75)
    created.append(("poi_bone_totem", obj, (4.0, -16.5, 0)))

    # ==========================================================================
    # 13. POI_Tent_Hide (Walkable spacious Wenja hide tent with centered open doorway!)
    # ==========================================================================
    bm = bmesh.new()
    r_base, h_top, segs = 2.65, 3.35, 8
    ring = []
    # Center segment i=0 symmetrically on -Y (-pi/2) so player walks straight in!
    for i in range(segs):
        ang = -math.pi * 0.5 - (math.pi / segs) + 2.0 * math.pi * i / segs
        ring.append(bm.verts.new((math.cos(ang) * r_base, math.sin(ang) * r_base, 0.0)))
    apex = bm.verts.new((0, 0, h_top))
    for i in range(segs):
        ni = (i + 1) % segs
        if i == 0:
            # Wide high walk-in doorway (~2.0m wide x 2.35m tall at apex) with rolled-back hide flaps!
            va = bm.verts.new(ring[i].co.lerp(apex.co, 0.72))
            vb = bm.verts.new(ring[ni].co.lerp(apex.co, 0.72))
            f = bm.faces.new((va, vb, apex))
            f.material_index = 1
        else:
            f = bm.faces.new((ring[i], ring[ni], apex))
            f.material_index = 0 if i % 2 == 1 else 1
    # Place 6 structural timber poles ONLY along closed walls (never crossing the -Y entrance!)
    for i in range(1, segs - 1):
        ang = -math.pi * 0.5 - (math.pi / segs) + 2.0 * math.pi * i / segs
        p0 = Vector((math.cos(ang) * (r_base * 0.98), math.sin(ang) * (r_base * 0.98), 0.0))
        p1 = Vector((-math.cos(ang) * 0.32, -math.sin(ang) * 0.32, h_top + 0.78))
        add_tapered_cylinder(bm, p0, p1, 0.08, 0.045, segs=5, mat_idx=2)
    obj = create_mesh_obj("POI_Tent_Hide", bm, [m_hide, m_hide_dark, m_bark_char], col_props, uv_density=0.6)
    created.append(("poi_tent", obj, (10.0, -16.5, 0)))

    # ==========================================================================
    # 14. POI_Stake_Wood (Sharpened tribal palisade wall segment)
    # ==========================================================================
    bm = bmesh.new()
    for i, x_off in enumerate((-1.1, -0.55, 0.0, 0.55, 1.1)):
        h = 2.35 + (i % 2) * 0.42
        tilt = (i - 2) * 0.07
        add_tapered_cylinder(bm, (x_off, 0, 0), (x_off + tilt, -0.18, h - 0.40), 0.14, 0.10, segs=5, mat_idx=0)
        add_tapered_cylinder(bm, (x_off + tilt, -0.18, h - 0.40), (x_off + tilt * 1.2, -0.25, h), 0.10, 0.008, segs=5, mat_idx=1)
    add_tapered_cylinder(bm, (-1.3, 0.06, 1.20), (1.3, 0.06, 1.25), 0.09, 0.09, segs=5, mat_idx=0)
    obj = create_mesh_obj("POI_Stake_Wood", bm, [m_bark_char, m_bone], col_props, uv_density=0.7)
    created.append(("poi_stake", obj, (16.0, -16.5, 0)))

    # ==========================================================================
    # 15. POI_Campfire (Detailed stone ring + charred log stack + glowing ember bed)
    # (Living animated shader flames, sparks & flickering light attach dynamically in Godot!)
    # ==========================================================================
    bm = bmesh.new()
    rng_cf = random.Random(155)
    # 11 varied river stones ringing the hearth
    for i in range(11):
        ang = 2.0 * math.pi * i / 11.0 + rng_cf.uniform(-0.08, 0.08)
        rr = 0.92 + rng_cf.uniform(-0.07, 0.08)
        add_icosphere_blob(bm, (math.cos(ang) * rr, math.sin(ang) * rr, 0.16),
                           (rng_cf.uniform(0.24, 0.34), rng_cf.uniform(0.20, 0.28), rng_cf.uniform(0.16, 0.25)),
                           subdivisions=1, jitter=0.22, seed=100 + i, mat_idx=0)
    # Glowing cracked charcoal & hot ember coal bed at base
    add_icosphere_blob(bm, (0.0, 0.0, 0.08), (0.76, 0.74, 0.20), subdivisions=2, jitter=0.16, seed=140, mat_idx=2)
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0 + 0.3
        add_icosphere_blob(bm, (math.cos(ang) * 0.32, math.sin(ang) * 0.32, 0.14),
                           (0.22, 0.18, 0.12), subdivisions=1, jitter=0.22, seed=145 + k, mat_idx=2)
    # 6 interlocking charred firewood logs leaned into a natural teepee / star stack
    for k in range(6):
        ang = 2.0 * math.pi * k / 6.0 + rng_cf.uniform(-0.12, 0.12)
        ca, sa = math.cos(ang), math.sin(ang)
        p_out = (ca * 0.78, sa * 0.78, 0.08)
        p_in = (-ca * 0.14 + sa * 0.08, -sa * 0.14 - ca * 0.08, 0.56 + (k % 2) * 0.14)
        add_tapered_cylinder(bm, p_out, p_in, 0.105, 0.065, segs=5, mat_idx=1)
    # 2 thick resting hearth logs on bottom
    add_tapered_cylinder(bm, (-0.75, -0.22, 0.12), (0.75, 0.22, 0.14), 0.11, 0.095, segs=5, mat_idx=1)
    add_tapered_cylinder(bm, (-0.25, 0.72, 0.14), (0.28, -0.70, 0.12), 0.10, 0.09, segs=5, mat_idx=1)

    obj = create_mesh_obj("POI_Campfire", bm, [m_rock_cliff, m_bark_char, m_ember_bed],
                          col_props, uv_density=0.9, glow_center=(0, 0, 0.28), glow_radius=1.45)
    created.append(("poi_campfire", obj, (20.5, -16.5, 0)))

    # ==========================================================================
    # 16. POI_Rock_Cave (Mossy prehistoric Lost Cave arch with bone-spike entrance)
    # ==========================================================================
    bm = bmesh.new()
    arch_specs = [
        ((-3.4, 0.0, 1.6),  (1.8, 3.8, 2.1), 201, 0),
        ((3.4,  0.0, 1.6),  (1.8, 3.8, 2.1), 202, 0),
        ((0.0,  3.4, 1.9),  (4.0, 1.7, 2.4), 203, 0),
        ((0.0,  0.6, 3.6),  (4.5, 3.8, 1.4), 204, 0),
        ((-1.9, -0.7, 3.1), (2.3, 1.9, 1.2), 205, 1),
        ((1.9,  -0.7, 3.1), (2.3, 1.9, 1.2), 206, 1),
        ((0.0,  0.9, 4.6),  (3.6, 2.9, 0.7), 207, 1),
    ]
    for pos, scl, sd, midx in arch_specs:
        add_icosphere_blob(bm, pos, scl, subdivisions=1, jitter=0.26, seed=sd, mat_idx=midx)
    # Tribal tusks framing cave mouth
    for side in (-1.0, 1.0):
        add_tapered_cylinder(bm, (side * 2.2, -1.8, 0.0), (side * 1.9, -1.9, 1.8), 0.14, 0.08, segs=5, mat_idx=2)
        add_tapered_cylinder(bm, (side * 1.9, -1.9, 1.8), (side * 1.3, -2.0, 2.7), 0.08, 0.02, segs=5, mat_idx=2)
    obj = create_mesh_obj("POI_Rock_Cave", bm, [m_rock_cliff, m_rock_moss, m_bone], col_props, uv_density=0.30)
    created.append(("poi_cave", obj, (27.5, -16.5, 0)))

    # ==========================================================================
    # 17. POI_Prehistoric_Hut (Walkable Wenja thatch & hide dome hut with centered wide door!)
    # ==========================================================================
    bm = bmesh.new()
    # Low stone foundation ring (wide clear gap at -Y entrance!)
    for i in range(10):
        ang = 2.0 * math.pi * i / 10.0
        if abs(ang - 1.5 * math.pi) < 0.62:
            continue
        add_icosphere_blob(bm, (math.cos(ang) * 2.55, math.sin(ang) * 2.55, 0.28),
                           (0.55, 0.48, 0.36), subdivisions=1, jitter=0.22, seed=410 + i, mat_idx=0)
    # Curved dome walls & layered thatch/hide roof (symmetrical tall walk-in doorway on -Y!)
    segs_h = 8
    r0_h, r1_h, r2_h = 2.65, 2.38, 1.25
    z0_h, z1_h, z2_h, z3_h = 0.0, 1.85, 2.85, 3.40
    rings_h = []
    for rad, zh in ((r0_h, z0_h), (r1_h, z1_h), (r2_h, z2_h)):
        ring = []
        for i in range(segs_h):
            ang = -math.pi * 0.5 - (math.pi / segs_h) + 2.0 * math.pi * i / segs_h
            ring.append(bm.verts.new((math.cos(ang) * rad, math.sin(ang) * rad, zh)))
        rings_h.append(ring)
    apex_h = bm.verts.new((0.0, 0.0, z3_h))
    for i in range(segs_h):
        ni = (i + 1) % segs_h
        if i != 0:  # Wide symmetrical walk-in doorway centered on -Y (~2.0m wide x 1.85m tall -> 2.6m at 1.4x scale!)
            f_wall = bm.faces.new((rings_h[0][i], rings_h[0][ni], rings_h[1][ni], rings_h[1][i]))
            f_wall.material_index = 1  # Hide/mud wall
        f_roof1 = bm.faces.new((rings_h[1][i], rings_h[1][ni], rings_h[2][ni], rings_h[2][i]))
        f_roof1.material_index = 2  # Layered golden thatch roof
        f_roof2 = bm.faces.new((rings_h[2][i], rings_h[2][ni], apex_h))
        f_roof2.material_index = 2
    # Timber framing poles placed ONLY on closed walls (never obstructing doorway!)
    for i in range(1, segs_h - 1):
        ang = -math.pi * 0.5 - (math.pi / segs_h) + 2.0 * math.pi * i / segs_h
        add_tapered_cylinder(bm, (math.cos(ang) * 2.68, math.sin(ang) * 2.68, 0.0),
                             (math.cos(ang) * 0.25, math.sin(ang) * 0.25, 3.80), 0.09, 0.05, segs=5, mat_idx=3)
    # Tall spacious porch awning framing the -Y entrance
    add_tapered_cylinder(bm, (-1.15, -2.95, 0.0), (-1.10, -2.85, 2.05), 0.10, 0.08, segs=5, mat_idx=3)
    add_tapered_cylinder(bm, ( 1.15, -2.95, 0.0), ( 1.10, -2.85, 2.05), 0.10, 0.08, segs=5, mat_idx=3)
    add_tapered_cylinder(bm, (-1.30, -2.85, 2.02), ( 1.30, -2.85, 2.02), 0.09, 0.09, segs=5, mat_idx=3)
    obj = create_mesh_obj("POI_Prehistoric_Hut", bm, [m_rock_cliff, m_hide, m_thatch, m_bark_char], col_props, uv_density=0.55)
    created.append(("poi_prehistoric_hut", obj, (-6.5, -24.5, 0)))

    # ==========================================================================
    # 18. POI_Mammoth_Bone_Hut (Walkable Ice Age Mammoth-Bone Hut with wide tusk arch!)
    # ==========================================================================
    bm = bmesh.new()
    segs_m = 8
    r_mb, r_mm = 2.75, 2.18
    ring_b, ring_m = [], []
    for i in range(segs_m):
        ang = -math.pi * 0.5 - (math.pi / segs_m) + 2.0 * math.pi * i / segs_m
        ring_b.append(bm.verts.new((math.cos(ang) * r_mb, math.sin(ang) * r_mb, 0.0)))
        ring_m.append(bm.verts.new((math.cos(ang) * r_mm, math.sin(ang) * r_mm, 1.92)))
    apex_m = bm.verts.new((0.0, 0.0, 3.15))
    for i in range(segs_m):
        ni = (i + 1) % segs_m
        if i != 0:
            f1 = bm.faces.new((ring_b[i], ring_b[ni], ring_m[ni], ring_m[i]))
            f1.material_index = 0
        f2 = bm.faces.new((ring_m[i], ring_m[ni], apex_m))
        f2.material_index = 3 if i % 2 == 0 else 0  # Snow-dusted hide dome!
    # Iconic arched mammoth rib & tusk framing ribs wrapping exterior (keeping -Y doorway clear!)
    for i in range(1, segs_m - 1):
        ang = -math.pi * 0.5 - (math.pi / segs_m) + 2.0 * math.pi * i / segs_m
        ca, sa = math.cos(ang), math.sin(ang)
        add_tapered_cylinder(bm, (ca * 2.85, sa * 2.85, 0.0), (ca * 2.28, sa * 2.28, 1.92), 0.14, 0.11, segs=5, mat_idx=1)
        add_tapered_cylinder(bm, (ca * 2.28, sa * 2.28, 1.92), (ca * 0.35, sa * 0.35, 3.30), 0.11, 0.05, segs=5, mat_idx=1)
    # Wide monumental crossed mammoth tusks framing entrance (-Y)
    for side in (-1.0, 1.0):
        add_tapered_cylinder(bm, (side * 1.48, -2.65, 0.0), (side * 1.32, -2.85, 1.85), 0.15, 0.10, segs=5, mat_idx=1)
        add_tapered_cylinder(bm, (side * 1.32, -2.85, 1.85), (side * 0.12, -2.92, 2.85), 0.10, 0.03, segs=5, mat_idx=1)
    # Stone & bone ring base (clear gap at -Y doorway!)
    for i in range(8):
        ang = 2.0 * math.pi * i / 8.0
        if abs(ang - 1.5 * math.pi) < 0.62:
            continue
        add_icosphere_blob(bm, (math.cos(ang) * 2.80, math.sin(ang) * 2.80, 0.32),
                           (0.55, 0.46, 0.38), subdivisions=1, jitter=0.22, seed=430 + i, mat_idx=2)
    obj = create_mesh_obj("POI_Mammoth_Bone_Hut", bm, [m_hide_dark, m_bone, m_rock_cliff, m_snow], col_props, uv_density=0.50)
    created.append(("poi_mammoth_bone_hut", obj, (1.5, -24.5, 0)))

    # ==========================================================================
    # 19. Prop_Reed_Clump (Prehistoric Peat Marsh tall reeds & cattails)
    # ==========================================================================
    bm = bmesh.new()
    rng_r = random.Random(450)
    for i in range(11):
        ang = 2.0 * math.pi * i / 11.0 + rng_r.uniform(-0.2, 0.2)
        dist = rng_r.uniform(0.08, 0.55)
        h = rng_r.uniform(1.15, 1.95)
        lean = rng_r.uniform(0.14, 0.38)
        px, py = math.cos(ang) * dist, math.sin(ang) * dist
        tx, ty = px + math.cos(ang) * lean, py + math.sin(ang) * lean
        add_tapered_cylinder(bm, (px, py, 0.0), (tx, ty, h), 0.035, 0.012, segs=4, mat_idx=0)
        if i % 2 == 0:
            # Brown cattail head near top
            p_lo = Vector((px, py, 0.0)).lerp(Vector((tx, ty, h)), 0.72)
            p_hi = Vector((px, py, 0.0)).lerp(Vector((tx, ty, h)), 0.90)
            add_tapered_cylinder(bm, p_lo, p_hi, 0.060, 0.055, segs=5, mat_idx=1)
    obj = create_mesh_obj("Prop_Reed_Clump", bm, [m_reed, m_cattail], col_props, uv_density=1.0)
    created.append(("prop_reed_clump", obj, (8.0, -24.5, 0)))

    # ==========================================================================
    # 20. Prop_Dead_Swamp_Tree (Gnarled prehistoric bog / geothermal deadwood snag)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0, 0, 0), (0.35, -0.10, 2.8), 0.48, 0.28, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (0.35, -0.10, 2.6), (-0.25, 0.25, 5.4), 0.28, 0.12, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-0.25, 0.25, 5.2), (0.15, 0.45, 7.2), 0.12, 0.03, segs=4, mat_idx=0)
    # Twisted bare claws/limbs
    add_tapered_cylinder(bm, (0.20, -0.05, 2.4), (1.75, -0.65, 3.8), 0.16, 0.04, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (1.10, -0.40, 3.2), (2.25,  0.20, 4.3), 0.08, 0.02, segs=4, mat_idx=0)
    add_tapered_cylinder(bm, (-0.05, 0.15, 3.8), (-1.85, 0.60, 5.1), 0.14, 0.03, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (-0.15, 0.20, 4.7), ( 0.95, 1.35, 6.2), 0.10, 0.02, segs=4, mat_idx=0)
    obj = create_mesh_obj("Prop_Dead_Swamp_Tree", bm, [m_deadwood], col_props, uv_density=0.55)
    created.append(("prop_dead_swamp_tree", obj, (14.5, -24.5, 0)))

    # ==========================================================================
    # 21. Prop_Obsidian_Rock (Volcanic Geothermal Basalt/Obsidian Crystal Spires)
    # ==========================================================================
    bm = bmesh.new()
    add_tapered_cylinder(bm, (0.0, 0.0, -0.2), (0.35, -0.15, 3.6), 0.95, 0.18, segs=6, mat_idx=0)
    add_tapered_cylinder(bm, (-0.95, 0.35, -0.2), (-1.45, 0.55, 2.5), 0.72, 0.14, segs=5, mat_idx=0)
    add_tapered_cylinder(bm, (0.85, 0.45, -0.2), (1.35, 0.65, 2.1), 0.65, 0.12, segs=5, mat_idx=0)
    add_icosphere_blob(bm, (0.0, 0.0, 0.55), (1.65, 1.35, 0.85), subdivisions=1, jitter=0.25, seed=470, mat_idx=1)
    obj = create_mesh_obj("Prop_Obsidian_Rock", bm, [m_obsidian, m_rock_cliff], col_props, uv_density=0.45)
    created.append(("prop_obsidian_rock", obj, (21.5, -24.5, 0)))

    # ==========================================================================
    # 22. Prop_Mammoth_Skeleton (Half-buried Ice Age Mammoth Ribcage & Tusks!)
    # ==========================================================================
    bm = bmesh.new()
    # Spine ridge half-buried along Y
    add_tapered_cylinder(bm, (0.0, -2.2, 0.35), (0.0, 2.4, 0.25), 0.24, 0.16, segs=5, mat_idx=0)
    # 6 pairs of giant curved ribs arching up out of the tundra/steppe earth
    for i in range(6):
        ry = -1.5 + i * 0.68
        rh = 1.65 - abs(i - 2.2) * 0.22
        rw = 1.35 - abs(i - 2.2) * 0.16
        for side in (-1.0, 1.0):
            add_tapered_cylinder(bm, (side * 0.15, ry, 0.32), (side * rw, ry, rh * 0.62), 0.11, 0.085, segs=4, mat_idx=0)
            add_tapered_cylinder(bm, (side * rw, ry, rh * 0.62), (side * (rw * 0.55), ry, rh), 0.085, 0.03, segs=4, mat_idx=0)
    # Giant weathered skull + sweeping tusks
    add_icosphere_blob(bm, (0.0, -2.65, 0.72), (0.72, 0.80, 0.75), subdivisions=1, jitter=0.18, seed=480, mat_idx=0)
    for side in (-1.0, 1.0):
        add_tapered_cylinder(bm, (side * 0.35, -3.1, 0.55), (side * 0.95, -4.2, 0.85), 0.16, 0.10, segs=5, mat_idx=0)
        add_tapered_cylinder(bm, (side * 0.95, -4.2, 0.85), (side * 0.65, -4.6, 1.95), 0.10, 0.02, segs=5, mat_idx=0)
    obj = create_mesh_obj("Prop_Mammoth_Skeleton", bm, [m_bone], col_props, uv_density=0.50)
    created.append(("prop_mammoth_skeleton", obj, (29.5, -24.5, 0)))

    # ==========================================================================
    # 23. Prop_Sleeping_Mat (Makeshift prehistoric woven-reed & animal-pelt bedroll!)
    # ==========================================================================
    bm = bmesh.new()
    # Woven reed/straw base mat (~1.18m wide x 2.25m long x 0.08m thick with organic uneven contour)
    nx_m, ny_m = 5, 8
    hw_m, hl_m = 0.60, 1.12
    top_g, bot_g = [], []
    rng_mat = random.Random(490)
    for iy in range(ny_m + 1):
        ty = iy / ny_m
        y = -hl_m + ty * (hl_m * 2.0)
        t_row, b_row = [], []
        for ix in range(nx_m + 1):
            tx = ix / nx_m
            x = -hw_m + tx * (hw_m * 2.0)
            edge_curl = 0.03 * (abs(tx - 0.5) * 2.0) ** 2
            ripple = math.sin(tx * math.pi * 2.0 + ty * math.pi * 3.0) * 0.015 + rng_mat.uniform(-0.006, 0.006)
            t_row.append(bm.verts.new((x, y, 0.075 + edge_curl + ripple)))
            b_row.append(bm.verts.new((x * 1.02, y * 1.01, -0.02)))
        top_g.append(t_row)
        bot_g.append(b_row)
    for iy in range(ny_m):
        for ix in range(nx_m):
            ft = bm.faces.new((top_g[iy][ix], top_g[iy][ix + 1], top_g[iy + 1][ix + 1], top_g[iy + 1][ix]))
            ft.material_index = 0  # Woven straw/reed mat
            fb = bm.faces.new((bot_g[iy][ix + 1], bot_g[iy][ix], bot_g[iy + 1][ix], bot_g[iy + 1][ix + 1]))
            fb.material_index = 0
    for ix in range(nx_m):
        bm.faces.new((bot_g[0][ix], bot_g[0][ix + 1], top_g[0][ix + 1], top_g[0][ix])).material_index = 0
        bm.faces.new((top_g[ny_m][ix], top_g[ny_m][ix + 1], bot_g[ny_m][ix + 1], bot_g[ny_m][ix])).material_index = 0
    for iy in range(ny_m):
        bm.faces.new((top_g[iy][0], top_g[iy + 1][0], bot_g[iy + 1][0], bot_g[iy][0])).material_index = 0
        bm.faces.new((bot_g[iy][nx_m], bot_g[iy + 1][nx_m], top_g[iy + 1][nx_m], top_g[iy][nx_m])).material_index = 0

    # Draped shaggy animal-pelt blanket covering lower 70% of the mat
    pt_g = []
    for iy in range(6):
        ty = iy / 5.0
        y = -0.95 + ty * 1.48
        row = []
        for ix in range(5):
            tx = ix / 4.0
            x = (-0.54 + tx * 1.08) * (0.94 + 0.12 * math.sin(ty * math.pi))
            z = 0.115 + math.sin(tx * math.pi) * 0.035 + math.sin(ty * math.pi * 2.5) * 0.018
            row.append(bm.verts.new((x, y, z)))
        pt_g.append(row)
    for iy in range(5):
        for ix in range(4):
            f = bm.faces.new((pt_g[iy][ix], pt_g[iy][ix + 1], pt_g[iy + 1][ix + 1], pt_g[iy + 1][ix]))
            f.material_index = 1  # Warm animal pelt blanket

    # Rolled animal-hide headrest bolster at the head end (+Y = +0.86m) + lashing ties
    add_tapered_cylinder(bm, (-0.50, 0.86, 0.18), (0.50, 0.86, 0.18), 0.15, 0.14, segs=7, mat_idx=2)
    add_tapered_cylinder(bm, (-0.32, 0.86, 0.185), (-0.28, 0.86, 0.185), 0.165, 0.165, segs=7, mat_idx=0)
    add_tapered_cylinder(bm, ( 0.28, 0.86, 0.185), ( 0.32, 0.86, 0.185), 0.165, 0.165, segs=7, mat_idx=0)

    # 2 small river pebbles pinning down the windy foot corners
    add_icosphere_blob(bm, (-0.56, -1.04, 0.09), (0.14, 0.12, 0.08), subdivisions=1, jitter=0.2, seed=491, mat_idx=3)
    add_icosphere_blob(bm, ( 0.55, -1.02, 0.09), (0.13, 0.11, 0.08), subdivisions=1, jitter=0.2, seed=492, mat_idx=3)

    obj = create_mesh_obj("Prop_Sleeping_Mat", bm, [m_mat_weave, m_hide, m_hide_dark, m_rock_cliff], col_props, uv_density=1.1, ao_bottom=0.65, ao_top=1.02)
    created.append(("prop_sleeping_mat", obj, (35.5, -24.5, 0)))

    # Export each individual prop at world origin as .glb for Godot
    godot_props_dir = os.path.join(OUTPUT_DIR, "demo_godot", "assets", "props")
    os.makedirs(godot_props_dir, exist_ok=True)
    for fname, obj, showcase_pos in created:
        obj.location = (0, 0, 0)
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        glb_path = os.path.join(EXPORT_DIR, f"{fname}.glb")
        bpy.ops.export_scene.gltf(
            filepath=glb_path,
            use_selection=True,
            export_format='GLB',
            export_yup=True,
        )
        if fname in ("poi_campfire", "prop_sleeping_mat", "poi_bonfire_pyre"):
            import shutil
            shutil.copy2(glb_path, os.path.join(godot_props_dir, f"{fname}.glb"))
        obj.location = showcase_pos

    # Warm golden-hour showcase floor, camera & lighting for preview_props.png
    bm_g = bmesh.new()
    bmesh.ops.create_grid(bm_g, x_segments=1, y_segments=1, size=65.0)
    m_ground = make_ps1_mat("Preview_Ground", (0.20, 0.18, 0.11), (0.12, 0.11, 0.07), (0.28, 0.24, 0.14), pattern="rock", seed=99)
    ground = create_mesh_obj("Preview_Floor", bm_g, [m_ground], col_props, uv_density=0.25, ao_bottom=0.88, ao_top=0.95)
    ground.location = (10.0, -8.0, -0.02)

    cam_data = bpy.data.cameras.new("Preview_Cam")
    cam_data.lens = 28.0
    cam = bpy.data.objects.new("Preview_Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (11.5, -54.0, 22.0)
    direction = Vector((11.5, -11.5, 2.8)) - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam

    sun_data = bpy.data.lights.new("Sun", type='SUN')
    sun_data.energy = 3.4
    sun_data.color = (1.0, 0.80, 0.56)
    sun = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(58), math.radians(14), math.radians(-38)), 'XYZ')

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.56, 0.48, 0.44, 1.0)
        bg.inputs["Strength"].default_value = 0.55

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = RENDER_PATH
    bpy.ops.render.render(write_still=True)
    print(f"Props generated successfully ({len(created)} props):", BLEND_PATH)


if __name__ == "__main__":
    build_all_props()
