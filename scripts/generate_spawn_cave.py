import bpy
import bmesh
import math
import os
import random
import shutil
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL PS1 — MOUNTAIN CAVE SPAWN GROTTO (prop_spawn_cave.glb)
# Built in Blender 5.2 LTS (authentic matte PS1 style: 64x64 Bayer-dithered
# Closest-filtered textures, packed images, vertex-color AO, Roughness = 0.96,
# Specular IOR Level = 0.0).
#
# Orientation:
#   Blender +Y (maps to Godot -Z under export_yup=True) = OPEN CAVE MOUTH
#   Blender -Y (maps to Godot +Z)                        = CLOSED CRAGGY BACK WALL
#   Open floor (no floor slab!) + deep buried rock skirt (-2.8m below Z=0) so
#   it seats seamlessly on the steep western mountain ridge with zero gaps.
#   Interior clear width ~4.8m, clear ceiling height ~3.5m.
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
EXPORT_PROPS_DIR = os.path.join(BASE_DIR, "exports", "props")
GODOT_PROPS_DIR = os.path.join(BASE_DIR, "demo_godot", "assets", "props")
os.makedirs(EXPORT_PROPS_DIR, exist_ok=True)
os.makedirs(GODOT_PROPS_DIR, exist_ok=True)

BAYER_4X4 = [
    [0,  8,  2, 10],
    [12, 4, 14,  6],
    [3, 11,  1,  9],
    [15, 7, 13,  5],
]


def clamp01(v):
    return max(0.0, min(1.0, v))


def quantize_ps1(c, x, y, levels=14):
    d = (BAYER_4X4[y & 3][x & 3] / 16.0 - 0.5) / levels
    return clamp01(round((c + d) * levels) / levels)


def make_ps1_image(name, base_rgb, dark_rgb, accent_rgb, pattern="rock", size=64, seed=42):
    if name in bpy.data.images:
        return bpy.data.images[name]
    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        v = y / float(size)
        for x in range(size):
            u = x / float(size)
            n = rng.uniform(-0.11, 0.11)
            if pattern == "rock":
                strata = math.sin(v * math.tau * 5.0 + math.sin(u * math.tau * 3.0) * 0.8) * 0.5 + 0.5
                crag = math.cos((u * 7.0 + v * 4.0) * math.tau) * 0.5 + 0.5
                t = clamp01(strata * 0.52 + crag * 0.28 + 0.15 + n * 1.3)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if t > 0.78:
                    k = (t - 0.78) / 0.22
                    r = r * (1.0 - k * 0.5) + accent_rgb[0] * (k * 0.5)
                    g = g * (1.0 - k * 0.5) + accent_rgb[1] * (k * 0.5)
                    b = b * (1.0 - k * 0.5) + accent_rgb[2] * (k * 0.5)
            elif pattern == "moss_rock":
                strata = math.sin(v * math.tau * 4.0 + math.cos(u * math.tau * 5.0) * 0.9) * 0.5 + 0.5
                moss_mask = clamp01(math.sin(u * math.tau * 3.0 + v * math.tau * 2.0) * 0.5 + 0.35 + n)
                t = clamp01(strata * 0.6 + 0.2 + n * 1.1)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if moss_mask > 0.56:
                    mk = (moss_mask - 0.56) / 0.44
                    r = r * (1.0 - mk * 0.72) + accent_rgb[0] * (mk * 0.72)
                    g = g * (1.0 - mk * 0.72) + accent_rgb[1] * (mk * 0.72)
                    b = b * (1.0 - mk * 0.72) + accent_rgb[2] * (mk * 0.72)
            elif pattern == "charred":
                coal = math.sin(u * math.tau * 9.0 + v * math.tau * 7.0) * 0.5 + 0.5
                t = clamp01(coal * 0.6 + n * 1.2)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if t > 0.85:
                    r = accent_rgb[0]
                    g = accent_rgb[1]
                    b = accent_rgb[2]
            else:
                t = clamp01(0.5 + n * 1.2)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
            idx = (y * size + x) * 4
            pixels[idx] = quantize_ps1(r, x, y, 14)
            pixels[idx + 1] = quantize_ps1(g, x, y, 14)
            pixels[idx + 2] = quantize_ps1(b, x, y, 14)
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_ps1_mat(name, base_rgb, dark_rgb, accent_rgb, pattern="rock", seed=42):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.96
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_ps1_image(f"Tex_PS1_{name}", base_rgb, dark_rgb, accent_rgb, pattern=pattern, size=64, seed=seed)
    tex.interpolation = 'Closest'
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def add_rock_blob(bm, center, scale_xyz, rng, subdivisions=1, jitter=0.22, mat_idx=0):
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    cx, cy, cz = center
    sx, sy, sz = scale_xyz
    for v in res["verts"]:
        j = 1.0 + rng.uniform(-jitter, jitter)
        v.co.x = cx + v.co.x * sx * j
        v.co.y = cy + v.co.y * sy * j
        v.co.z = cz + v.co.z * sz * j
    for f in bm.faces:
        if all(v in res["verts"] for v in f.verts):
            f.material_index = mat_idx


def add_tapered_seg(bm, p0, p1, r0, r1, segs=6, mat_idx=0):
    v0, v1 = Vector(p0), Vector(p1)
    diff = v1 - v0
    if diff.length < 1e-4:
        return
    z_ax = diff.normalized()
    up_ref = Vector((0, 0, 1)) if abs(z_ax.z) < 0.9 else Vector((1, 0, 0))
    x_ax = up_ref.cross(z_ax).normalized()
    y_ax = z_ax.cross(x_ax).normalized()
    ring0, ring1 = [], []
    for i in range(segs):
        a = (i / float(segs)) * math.tau
        d = x_ax * math.cos(a) + y_ax * math.sin(a)
        ring0.append(bm.verts.new(v0 + d * r0))
        ring1.append(bm.verts.new(v1 + d * r1))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i])).material_index = mat_idx
    bm.faces.new(list(reversed(ring0))).material_index = mat_idx
    bm.faces.new(ring1).material_index = mat_idx


def apply_box_uv_and_ao(obj, uv_scale=0.32):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.verify()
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
            # Deeper darker AO inside the cave back (-Y), brighter sun-kissed rim (+Y & top)
            depth_ao = clamp01((co.y + 4.8) / 8.6)
            height_ao = clamp01((co.z + 1.5) / 6.2)
            shade = 0.44 + 0.36 * depth_ao + 0.24 * height_ao
            loop[col_layer] = (clamp01(shade), clamp01(shade), clamp01(shade), 1.0)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def build_spawn_cave():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(20261224)
    bm = bmesh.new()

    m_rock = make_ps1_mat("Cave_Granite", (0.42, 0.39, 0.35), (0.20, 0.18, 0.16), (0.58, 0.54, 0.48), pattern="rock", seed=101)
    m_moss = make_ps1_mat("Cave_MossRock", (0.37, 0.36, 0.31), (0.18, 0.17, 0.15), (0.30, 0.39, 0.21), pattern="moss_rock", seed=102)
    m_dark = make_ps1_mat("Cave_InnerDark", (0.28, 0.25, 0.22), (0.12, 0.11, 0.10), (0.40, 0.36, 0.31), pattern="rock", seed=103)
    m_char = make_ps1_mat("Cave_Charred", (0.16, 0.11, 0.08), (0.07, 0.05, 0.04), (0.72, 0.28, 0.08), pattern="charred", seed=104)
    m_bone = make_ps1_mat("Cave_Bone", (0.86, 0.80, 0.67), (0.55, 0.49, 0.39), (0.95, 0.91, 0.82), pattern="rock", seed=105)

    # Build thick hollow arched rock grotto shell from Y = -4.8 (closed back) to Y = +3.8 (open mouth)
    # Bottom skirt extends down to Z = -2.8m so it hugs sloped terrain with zero hovering gaps!
    y_stations = [-4.8, -3.5, -1.8, 0.0, 1.8, 3.0, 3.8]
    arch_segs = 11  # angle 0 (right floor) -> PI (left floor)
    inner_rings = []
    outer_rings = []

    for iy, y in enumerate(y_stations):
        ty = iy / float(len(y_stations) - 1)  # 0 at back wall, 1 at open mouth
        # Spacious interior (clear width ~4.8m, height ~3.5m), flaring gently at the mouth
        if iy == 0:
            rx_in, rz_in = 1.65, 2.35
        elif iy == 1:
            rx_in, rz_in = 2.45, 3.25
        else:
            rx_in, rz_in = 2.55 + 0.35 * ty, 3.50 + 0.12 * math.sin(ty * math.pi)
        thick_x = 1.25 + 0.35 * (1.0 - ty)
        thick_z = 1.35 + 0.55 * (1.0 - ty)

        in_row = []
        out_row = []
        for ia in range(arch_segs + 1):
            ta = ia / float(arch_segs)
            ang = ta * math.pi  # 0 = +X right, PI/2 = +Z ceiling, PI = -X left
            # Pull lowest foot verts down to Z = -2.8m as buried terrain skirt
            is_skirt = (ia == 0 or ia == arch_segs)
            in_j = rng.uniform(-0.18, 0.18) if not is_skirt else 0.0
            out_j = rng.uniform(-0.28, 0.34) if not is_skirt else rng.uniform(-0.12, 0.12)
            y_j = rng.uniform(-0.18, 0.18) if (iy == len(y_stations) - 1 and not is_skirt) else 0.0

            ix = math.cos(ang) * (rx_in + in_j)
            iz = -2.8 if is_skirt else (math.sin(ang) * (rz_in + in_j * 0.8))
            ox = math.cos(ang) * (rx_in + thick_x + out_j)
            oz = -2.8 if is_skirt else (math.sin(ang) * (rz_in + thick_z + out_j))
            # Flatten crown subtly so it blends like a natural craggy mountainside ridge
            if oz > 4.2:
                oz = 4.2 + (oz - 4.2) * 0.55

            in_row.append(bm.verts.new((ix, y + y_j, iz)))
            out_row.append(bm.verts.new((ox, y + y_j * 1.1, oz)))
        inner_rings.append(in_row)
        outer_rings.append(out_row)

    # Connect inner tunnel walls (normals facing INWARD toward player!) and outer shell (facing OUTWARD!)
    for iy in range(len(y_stations) - 1):
        for ia in range(arch_segs):
            # Inner ceiling/wall faces
            fi = bm.faces.new((
                inner_rings[iy][ia],
                inner_rings[iy][ia + 1],
                inner_rings[iy + 1][ia + 1],
                inner_rings[iy + 1][ia],
            ))
            fi.material_index = 2 if iy < 3 else 0
            # Outer hillside rock faces (mossy near top & mouth!)
            fo = bm.faces.new((
                outer_rings[iy][ia],
                outer_rings[iy + 1][ia],
                outer_rings[iy + 1][ia + 1],
                outer_rings[iy][ia + 1],
            ))
            fo.material_index = 1 if (2 <= ia <= arch_segs - 3) else 0

    # Stitch thick rocky cave mouth rim (iy = last) — leaves mouth COMPLETELY OPEN along +Y!
    last_i = len(y_stations) - 1
    for ia in range(arch_segs):
        fr = bm.faces.new((
            inner_rings[last_i][ia],
            inner_rings[last_i][ia + 1],
            outer_rings[last_i][ia + 1],
            outer_rings[last_i][ia],
        ))
        fr.material_index = 0 if (ia < 2 or ia > arch_segs - 3) else 1

    # Close the cave back wall solidly at Y = -4.8 (both inner face and outer cliff face!)
    c_in = bm.verts.new((0.0, -5.25, 0.95))
    c_out = bm.verts.new((0.0, -6.55, 1.05))
    for ia in range(arch_segs):
        bm.faces.new((inner_rings[0][ia + 1], inner_rings[0][ia], c_in)).material_index = 2
        bm.faces.new((outer_rings[0][ia], outer_rings[0][ia + 1], c_out)).material_index = 0
    # Close bottom of back wall down to Z = -2.8 skirt
    b_in_l = inner_rings[0][arch_segs]
    b_in_r = inner_rings[0][0]
    b_out_l = outer_rings[0][arch_segs]
    b_out_r = outer_rings[0][0]
    bm.faces.new((b_in_r, b_in_l, c_in)).material_index = 2
    bm.faces.new((b_out_l, b_out_r, c_out)).material_index = 0

    # Jagged craggy rock arch rim boulders framing the cave entrance (kept outside clear 4.6m opening!)
    rim_boulders = [
        ((-3.55, 3.6,  0.35), (1.15, 1.05, 1.65), 0),
        (( 3.55, 3.5,  0.40), (1.20, 1.10, 1.75), 0),
        ((-2.95, 3.8,  2.55), (1.35, 1.00, 1.10), 1),
        (( 2.95, 3.8,  2.65), (1.30, 1.05, 1.05), 1),
        ((-1.40, 3.85, 3.85), (1.60, 1.25, 0.95), 1),
        (( 1.35, 3.90, 3.80), (1.65, 1.20, 1.00), 1),
        (( 0.00, 3.70, 4.35), (1.90, 1.45, 0.95), 1),
        # Buttress crags anchoring outer rear into the mountain ridge
        ((-4.20, -1.8, 0.8),  (1.55, 2.25, 2.85), 0),
        (( 4.15, -1.5, 0.9),  (1.65, 2.35, 2.95), 0),
        (( 0.00, -5.6, 1.8),  (3.25, 1.65, 2.95), 1),
    ]
    for pos, scl, midx in rim_boulders:
        add_rock_blob(bm, pos, scl, rng, subdivisions=1, jitter=0.20, mat_idx=midx)

    # 4 hanging low-poly stalactites along the upper entrance lip (clear above 2.65m headroom!)
    stalactites = [
        (-1.45, 3.25, 3.35, 0.19, 0.58),
        (-0.35, 3.45, 3.48, 0.22, 0.65),
        ( 0.72, 3.38, 3.42, 0.18, 0.52),
        ( 1.55, 3.20, 3.28, 0.20, 0.60),
    ]
    for sx, sy, sz, sr, slen in stalactites:
        add_tapered_seg(bm, (sx, sy, sz), (sx + rng.uniform(-0.06, 0.06), sy, sz - slen), sr, 0.03, segs=5, mat_idx=2)

    # Atmospheric burnt fire-ring stones + charred stakes tucked on back-left cave floor
    fx, fy = -1.45, -2.55
    for k in range(7):
        a = (k / 7.0) * math.tau
        add_rock_blob(bm, (fx + math.cos(a) * 0.52, fy + math.sin(a) * 0.48, 0.06), (0.19, 0.17, 0.14), rng, subdivisions=1, jitter=0.18, mat_idx=2)
    add_tapered_seg(bm, (fx - 0.26, fy - 0.12, 0.08), (fx + 0.16, fy + 0.14, 0.14), 0.075, 0.058, segs=6, mat_idx=3)
    add_tapered_seg(bm, (fx + 0.22, fy - 0.18, 0.08), (fx - 0.14, fy + 0.22, 0.16), 0.070, 0.052, segs=6, mat_idx=3)
    # Scattered pale bones beside the dying cave embers
    add_tapered_seg(bm, (fx + 0.62, fy - 0.25, 0.05), (fx + 0.96, fy - 0.05, 0.06), 0.035, 0.028, segs=5, mat_idx=4)
    add_tapered_seg(bm, (fx + 0.56, fy + 0.18, 0.05), (fx + 0.84, fy + 0.34, 0.05), 0.032, 0.024, segs=5, mat_idx=4)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Prop_Spawn_Cave")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Prop_Spawn_Cave", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in [m_rock, m_moss, m_dark, m_char, m_bone]:
        obj.data.materials.append(m)
    apply_box_uv_and_ao(obj, uv_scale=0.30)

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    out_glb = os.path.join(EXPORT_PROPS_DIR, "prop_spawn_cave.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        use_selection=True,
        export_format='GLB',
        export_yup=True,
    )
    godot_glb = os.path.join(GODOT_PROPS_DIR, "prop_spawn_cave.glb")
    shutil.copy2(out_glb, godot_glb)
    print(f"Exported Mountain Cave GLB -> {godot_glb} ({os.path.getsize(godot_glb)} bytes)")


if __name__ == "__main__":
    build_spawn_cave()
