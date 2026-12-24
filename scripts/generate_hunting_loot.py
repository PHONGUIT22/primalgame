import bpy
import bmesh
import math
import os
import random
import shutil
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — HUNTING LOOT 3D PROPS (.glb) & MATCHING 256x256 UI ICONS (.png)
# Built in Blender 5.2 LTS (authentic matte PS1 style: 64x64 Bayer-dithered
# Closest-filtered textures, packed images, vertex-color AO, Roughness = 0.96,
# Specular IOR Level = 0.0).
#
# Exports 4 .glb props to exports/props/ AND demo_godot/assets/props/:
#   - loot_goat_hide.glb
#   - loot_mammoth_hide.glb
#   - loot_elder_mammoth_hide.glb
#   - loot_mammoth_tusk.glb
#
# Renders 7 crisp transparent 256x256 RGBA icons to demo_godot/assets/ui/:
#   - icon_goat_hide.png
#   - icon_mammoth_hide.png
#   - icon_elder_mammoth_hide.png
#   - icon_mammoth_tusk.png
#   - icon_pouch.png
#   - icon_armor_mammoth.png
#   - icon_armor_elder.png
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
EXPORT_PROPS_DIR = os.path.join(BASE_DIR, "exports", "props")
GODOT_PROPS_DIR = os.path.join(BASE_DIR, "demo_godot", "assets", "props")
UI_OUT_DIR = os.path.join(BASE_DIR, "demo_godot", "assets", "ui")

os.makedirs(EXPORT_PROPS_DIR, exist_ok=True)
os.makedirs(GODOT_PROPS_DIR, exist_ok=True)
os.makedirs(UI_OUT_DIR, exist_ok=True)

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


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_ps1_image(name, base_rgb, dark_rgb, accent_rgb, pattern="fur", size=64, seed=11):
    if name in bpy.data.images:
        return bpy.data.images[name]
    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)

    for y in range(size):
        v = y / float(size)
        for x in range(size):
            u = x / float(size)
            n = rng.uniform(-0.10, 0.10)
            if pattern == "fur":
                streak = math.sin(u * math.tau * 7.0 + math.sin(v * math.tau * 3.0) * 1.4) * 0.5 + 0.5
                tuft = math.sin(v * math.tau * 9.0 + math.cos(u * math.tau * 5.0) * 0.9) * 0.5 + 0.5
                t = clamp01(streak * 0.55 + tuft * 0.30 + n * 1.4)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if t > 0.76:
                    k = (t - 0.76) / 0.24
                    r = r * (1.0 - k * 0.65) + accent_rgb[0] * (k * 0.65)
                    g = g * (1.0 - k * 0.65) + accent_rgb[1] * (k * 0.65)
                    b = b * (1.0 - k * 0.65) + accent_rgb[2] * (k * 0.65)
            elif pattern == "elder_fur":
                # Dark umber shaggy fur with frosted silver-white tips/bands
                streak = math.sin(u * math.tau * 8.0 + math.sin(v * math.tau * 4.0) * 1.8) * 0.5 + 0.5
                frost = clamp01((v - 0.42) * 1.65 + math.sin(u * math.tau * 5.0) * 0.22 + n * 0.9)
                t = clamp01(streak * 0.65 + n * 1.2)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if frost > 0.52:
                    fk = (frost - 0.52) / 0.48
                    r = r * (1.0 - fk * 0.78) + accent_rgb[0] * (fk * 0.78)
                    g = g * (1.0 - fk * 0.78) + accent_rgb[1] * (fk * 0.78)
                    b = b * (1.0 - fk * 0.78) + accent_rgb[2] * (fk * 0.78)
            elif pattern == "leather":
                grain = math.sin(u * math.tau * 4.0 + v * math.tau * 3.0) * 0.12
                mottle = math.cos(u * math.tau * 6.0 - v * math.tau * 5.0) * 0.12
                t = clamp01(0.55 + grain + mottle + n * 1.1)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
                if abs(u - 0.5) < 0.08 or abs(v - 0.5) < 0.05:
                    r = r * 0.65 + accent_rgb[0] * 0.35
                    g = g * 0.65 + accent_rgb[1] * 0.35
                    b = b * 0.65 + accent_rgb[2] * 0.35
            elif pattern == "ivory":
                # Concentric growth-ring ridges along V with darker root near v = 0
                rings = (math.sin(v * math.tau * 11.0 + math.sin(u * math.tau * 2.0) * 0.35) * 0.5 + 0.5)
                root_fade = clamp01(v * 2.6)
                t = clamp01(0.45 + rings * 0.42 + n * 0.65)
                r = dark_rgb[0] * (1.0 - root_fade) + (base_rgb[0] * (0.72 + 0.28 * t)) * root_fade
                g = dark_rgb[1] * (1.0 - root_fade) + (base_rgb[1] * (0.70 + 0.30 * t)) * root_fade
                b = dark_rgb[2] * (1.0 - root_fade) + (base_rgb[2] * (0.68 + 0.32 * t)) * root_fade
                if rings > 0.80 and root_fade > 0.35:
                    r = r * 0.65 + accent_rgb[0] * 0.35
                    g = g * 0.65 + accent_rgb[1] * 0.35
                    b = b * 0.65 + accent_rgb[2] * 0.35
            elif pattern == "rope":
                twist = math.sin((u * 14.0 + v * 10.0) * math.tau) * 0.5 + 0.5
                t = clamp01(twist * 0.72 + 0.2 + n * 0.8)
                r = dark_rgb[0] * (1.0 - t) + base_rgb[0] * t
                g = dark_rgb[1] * (1.0 - t) + base_rgb[1] * t
                b = dark_rgb[2] * (1.0 - t) + base_rgb[2] * t
            else:
                t = clamp01(0.5 + n * 1.4)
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


def make_ps1_mat(name, base_rgb, dark_rgb, accent_rgb, pattern="fur", seed=11):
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


def apply_box_uv_and_ao(obj, uv_scale=1.2, ao_low=0.68, ao_high=1.02):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.verify()

    zs = [v.co.z for v in bm.verts]
    z_min = min(zs) if zs else 0.0
    z_span = max(0.05, (max(zs) - z_min) if zs else 1.0)

    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * uv_scale + 0.5, co.y * uv_scale + 0.5)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y * uv_scale + 0.5, co.z * uv_scale + 0.5)
            else:
                loop[uv_layer].uv = (co.x * uv_scale + 0.5, co.z * uv_scale + 0.5)
            h_t = clamp01((co.z - z_min) / z_span)
            shade = ao_low + (ao_high - ao_low) * h_t
            shade *= 0.88 + 0.12 * clamp01(n.z * 0.5 + 0.5)
            loop[col_layer] = (shade, shade, shade, 1.0)

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def finish_mesh(name, bm, mats, uv_scale=1.2, ao_low=0.68, ao_high=1.02, seat_z0=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in mats:
        obj.data.materials.append(m)
    if seat_z0 and obj.data.vertices:
        z_min = min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices:
            v.co.z -= z_min
        obj.data.update()
    apply_box_uv_and_ao(obj, uv_scale=uv_scale, ao_low=ao_low, ao_high=ao_high)
    return obj


def add_cylinder_seg(bm, p0, p1, r0, r1, segs=8, mat_idx=0, cap=True):
    v0 = Vector(p0)
    v1 = Vector(p1)
    diff = v1 - v0
    length = diff.length
    if length < 1e-4:
        return
    z_axis = diff.normalized()
    up_ref = Vector((0, 0, 1)) if abs(z_axis.z) < 0.92 else Vector((1, 0, 0))
    x_axis = up_ref.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()

    ring0, ring1 = [], []
    for i in range(segs):
        a = (i / float(segs)) * math.tau
        dir_v = x_axis * math.cos(a) + y_axis * math.sin(a)
        ring0.append(bm.verts.new(v0 + dir_v * r0))
        ring1.append(bm.verts.new(v1 + dir_v * r1))
    for i in range(segs):
        ni = (i + 1) % segs
        f = bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
        f.material_index = mat_idx
    if cap:
        f0 = bm.faces.new(list(reversed(ring0)))
        f0.material_index = mat_idx
        f1 = bm.faces.new(ring1)
        f1.material_index = mat_idx


def add_tuft_cone(bm, base_pos, direction, radius, length, segs=5, mat_idx=0):
    add_cylinder_seg(bm, base_pos, Vector(base_pos) + Vector(direction).normalized() * length, radius, radius * 0.14, segs=segs, mat_idx=mat_idx)


def add_rolled_hide_bundle(bm, length, radius, mat_fur, mat_leather, mat_rope, mat_stripe=None, seed=1, fur_tufts=8, strap_offset=0.22):
    rng = random.Random(seed)
    segs_u = 10
    segs_v = 6
    # Outer slightly flattened pelt roll along X
    rings = []
    for iv in range(segs_v + 1):
        tv = iv / float(segs_v)
        x = -length * 0.5 + tv * length
        bulge = 0.88 + 0.18 * math.sin(tv * math.pi)
        row = []
        for iu in range(segs_u):
            a = (iu / float(segs_u)) * math.tau
            wob = 1.0 + math.sin(a * 3.0 + tv * 5.0) * 0.06 + rng.uniform(-0.04, 0.04)
            ry = radius * bulge * wob * 1.12
            rz = radius * bulge * wob * 0.78
            row.append(bm.verts.new((x, math.cos(a) * ry, math.sin(a) * rz + radius * 0.80)))
        rings.append(row)
    for iv in range(segs_v):
        for iu in range(segs_u):
            ni = (iu + 1) % segs_u
            f = bm.faces.new((rings[iv][iu], rings[iv][ni], rings[iv + 1][ni], rings[iv + 1][iu]))
            # Subtle spine stripe along top crest or underside leather peek
            if mat_stripe is not None and 1 <= iu <= 3:
                f.material_index = mat_stripe
            elif iu >= 6 and iu <= 8:
                f.material_index = mat_leather
            else:
                f.material_index = mat_fur
    # Hollow/spiral leather end caps
    for end_idx, sign in ((0, -1), (segs_v, 1)):
        x_end = -length * 0.5 if sign < 0 else length * 0.5
        c_v = bm.verts.new((x_end + sign * 0.01, 0.0, radius * 0.80))
        ring = rings[end_idx]
        for iu in range(segs_u):
            ni = (iu + 1) % segs_u
            verts = (c_v, ring[ni], ring[iu]) if sign < 0 else (c_v, ring[iu], ring[ni])
            f = bm.faces.new(verts)
            f.material_index = mat_leather

    # Unrolled draped pelt flap extending forward (+Y) so silhouette unmistakably reads as an animal hide!
    nx, ny = 6, 5
    top_g, bot_g = [], []
    thick = max(0.022, radius * 0.14)
    for iy in range(ny):
        ty = iy / float(ny - 1)
        y = radius * 0.45 + ty * (length * 0.62)
        t_row, b_row = [], []
        for ix in range(nx):
            tx = ix / float(nx - 1)
            fan = 0.84 + 0.34 * math.sin(ty * math.pi * 0.85)
            x = (-length * 0.44 + tx * length * 0.88) * fan
            ruffle = math.sin(tx * math.tau * 2.0 + seed) * 0.018 * ty
            z_bot = 0.015 + (1.0 - ty) * (radius * 0.24) + abs(tx - 0.5) * 0.04
            t_row.append(bm.verts.new((x, y, z_bot + thick + ruffle)))
            b_row.append(bm.verts.new((x, y, z_bot)))
        top_g.append(t_row)
        bot_g.append(b_row)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            ft = bm.faces.new((top_g[iy][ix], top_g[iy][ix + 1], top_g[iy + 1][ix + 1], top_g[iy + 1][ix]))
            ft.material_index = mat_stripe if (mat_stripe is not None and ix in (2, 3)) else mat_fur
            fb = bm.faces.new((bot_g[iy][ix], bot_g[iy + 1][ix], bot_g[iy + 1][ix + 1], bot_g[iy][ix + 1]))
            fb.material_index = mat_leather
    # Stitch rim edges of draped flap
    for ix in range(nx - 1):
        f_front = bm.faces.new((bot_g[ny - 1][ix], bot_g[ny - 1][ix + 1], top_g[ny - 1][ix + 1], top_g[ny - 1][ix]))
        f_front.material_index = mat_fur
    for iy in range(ny - 1):
        f_l = bm.faces.new((bot_g[iy][0], top_g[iy][0], top_g[iy + 1][0], bot_g[iy + 1][0]))
        f_l.material_index = mat_fur
        f_r = bm.faces.new((bot_g[iy][nx - 1], bot_g[iy + 1][nx - 1], top_g[iy + 1][nx - 1], top_g[iy][nx - 1]))
        f_r.material_index = mat_fur

    # Chunky fur tufts along roll top & flap edge
    for i in range(fur_tufts):
        tx = -length * 0.42 + (i / float(max(1, fur_tufts - 1))) * length * 0.84
        dir_v = (rng.uniform(-0.18, 0.18), rng.uniform(-0.22, 0.30), 1.0)
        add_tuft_cone(
            bm,
            (tx, rng.uniform(-radius * 0.45, radius * 0.30), radius * 1.38),
            dir_v,
            radius * rng.uniform(0.20, 0.30),
            radius * rng.uniform(0.32, 0.58),
            segs=5,
            mat_idx=mat_stripe if (mat_stripe is not None and i % 2 == 0) else mat_fur,
        )

    # Twin sinew / leather tie straps cinching the roll
    for sx in (-length * strap_offset, length * strap_offset):
        add_cylinder_seg(
            bm,
            (sx - 0.024, 0.0, radius * 0.80),
            (sx + 0.024, 0.0, radius * 0.80),
            radius * 1.06,
            radius * 1.06,
            segs=10,
            mat_idx=mat_rope,
            cap=False,
        )


def build_goat_hide():
    bm = bmesh.new()
    m_wool = make_ps1_mat("Goat_Wool", (0.86, 0.80, 0.67), (0.64, 0.57, 0.46), (0.96, 0.92, 0.83), pattern="fur", seed=201)
    m_stripe = make_ps1_mat("Goat_Spine", (0.56, 0.46, 0.34), (0.36, 0.28, 0.20), (0.72, 0.61, 0.48), pattern="fur", seed=202)
    m_leather = make_ps1_mat("Goat_Leather", (0.48, 0.32, 0.19), (0.30, 0.18, 0.10), (0.60, 0.43, 0.28), pattern="leather", seed=203)
    m_sinew = make_ps1_mat("Goat_Sinew", (0.72, 0.60, 0.42), (0.44, 0.34, 0.22), (0.85, 0.74, 0.56), pattern="rope", seed=204)
    add_rolled_hide_bundle(bm, length=0.68, radius=0.145, mat_fur=0, mat_leather=2, mat_rope=3, mat_stripe=1, seed=201, fur_tufts=7, strap_offset=0.24)
    return finish_mesh("Loot_Goat_Hide", bm, [m_wool, m_stripe, m_leather, m_sinew], uv_scale=1.9)


def build_mammoth_hide():
    bm = bmesh.new()
    m_fur = make_ps1_mat("Mammoth_Fur", (0.46, 0.25, 0.14), (0.25, 0.12, 0.06), (0.64, 0.39, 0.22), pattern="fur", seed=301)
    m_dark = make_ps1_mat("Mammoth_Fur_Dark", (0.30, 0.16, 0.09), (0.14, 0.07, 0.04), (0.46, 0.26, 0.15), pattern="fur", seed=302)
    m_leather = make_ps1_mat("Mammoth_Leather", (0.36, 0.21, 0.13), (0.20, 0.11, 0.06), (0.50, 0.31, 0.18), pattern="leather", seed=303)
    m_strap = make_ps1_mat("Mammoth_Strap", (0.22, 0.13, 0.08), (0.10, 0.05, 0.03), (0.36, 0.22, 0.12), pattern="rope", seed=304)
    add_rolled_hide_bundle(bm, length=0.92, radius=0.21, mat_fur=0, mat_leather=2, mat_rope=3, mat_stripe=1, seed=301, fur_tufts=12, strap_offset=0.26)
    # Crossed rawhide lashing belt over the thick bundle
    add_cylinder_seg(bm, (-0.30, -0.18, 0.22), (0.30, 0.18, 0.25), 0.028, 0.028, segs=6, mat_idx=3)
    add_cylinder_seg(bm, (-0.30, 0.18, 0.22), (0.30, -0.18, 0.25), 0.028, 0.028, segs=6, mat_idx=3)
    return finish_mesh("Loot_Mammoth_Hide", bm, [m_fur, m_dark, m_leather, m_strap], uv_scale=1.5)


def build_elder_mammoth_hide():
    bm = bmesh.new()
    m_elder = make_ps1_mat("Elder_Fur", (0.22, 0.19, 0.18), (0.09, 0.08, 0.08), (0.82, 0.85, 0.88), pattern="elder_fur", seed=401)
    m_frost = make_ps1_mat("Elder_Frost_Crest", (0.76, 0.80, 0.84), (0.48, 0.51, 0.55), (0.95, 0.97, 0.99), pattern="fur", seed=402)
    m_leather = make_ps1_mat("Elder_Leather", (0.24, 0.18, 0.15), (0.12, 0.09, 0.07), (0.36, 0.28, 0.23), pattern="leather", seed=403)
    m_bone = make_ps1_mat("Elder_Bone_Clasp", (0.88, 0.82, 0.68), (0.58, 0.51, 0.39), (0.96, 0.92, 0.82), pattern="ivory", seed=404)
    add_rolled_hide_bundle(bm, length=1.06, radius=0.245, mat_fur=0, mat_leather=2, mat_rope=2, mat_stripe=1, seed=401, fur_tufts=16, strap_offset=0.27)
    # Extra shaggy frosted mane spikes across the shoulders
    rng = random.Random(409)
    for i in range(9):
        tx = -0.44 + (i / 8.0) * 0.88
        add_tuft_cone(bm, (tx, -0.08 + rng.uniform(-0.08, 0.08), 0.38), (rng.uniform(-0.2, 0.2), -0.35, 0.92), 0.068, 0.18, segs=5, mat_idx=1)
    # Carved ivory bone-clasp toggles pinning the dark straps
    for sx in (-0.285, 0.285):
        add_cylinder_seg(bm, (sx - 0.06, -0.255, 0.21), (sx + 0.06, -0.255, 0.23), 0.032, 0.022, segs=6, mat_idx=3)
    return finish_mesh("Loot_Elder_Mammoth_Hide", bm, [m_elder, m_frost, m_leather, m_bone], uv_scale=1.35)


def build_mammoth_tusk():
    bm = bmesh.new()
    m_ivory = make_ps1_mat("Tusk_Ivory", (0.91, 0.84, 0.68), (0.44, 0.34, 0.22), (0.98, 0.94, 0.84), pattern="ivory", seed=501)
    m_root = make_ps1_mat("Tusk_Root", (0.38, 0.28, 0.19), (0.19, 0.13, 0.08), (0.54, 0.42, 0.29), pattern="ivory", seed=502)

    segs_len = 16
    segs_rad = 9
    rings = []
    for i in range(segs_len + 1):
        t = i / float(segs_len)
        # Double-curved mammoth ivory arc (sweeps out, down slightly, then curls dramatically upward!)
        x = -0.52 + t * 1.12
        y = math.sin(t * math.pi * 0.92) * 0.24 - 0.06 * t
        z = 0.09 + math.pow(t, 1.85) * 0.56 - math.sin(t * math.pi) * 0.11
        r = 0.105 * (1.0 - t * 0.86)
        if i == 0:
            r *= 0.92
        # Slight ring growth-ridge bump
        r *= (1.0 + 0.04 * math.sin(t * math.tau * 7.0))

        t_next = min(1.0, t + 0.03)
        xn = -0.52 + t_next * 1.12
        yn = math.sin(t_next * math.pi * 0.92) * 0.24 - 0.06 * t_next
        zn = 0.09 + math.pow(t_next, 1.85) * 0.56 - math.sin(t_next * math.pi) * 0.11
        tang = Vector((xn - x, yn - y, zn - z))
        if tang.length < 1e-4:
            tang = Vector((1, 0, 0))
        tang.normalize()
        up_ref = Vector((0, 0, 1)) if abs(tang.z) < 0.9 else Vector((0, 1, 0))
        ax = up_ref.cross(tang).normalized()
        ay = tang.cross(ax).normalized()
        center = Vector((x, y, z))

        ring = []
        for j in range(segs_rad):
            a = (j / float(segs_rad)) * math.tau
            ring.append(bm.verts.new(center + (ax * math.cos(a) + ay * math.sin(a)) * r))
        rings.append(ring)

    for i in range(segs_len):
        mat_i = 1 if i < 2 else 0
        for j in range(segs_rad):
            nj = (j + 1) % segs_rad
            f = bm.faces.new((rings[i][j], rings[i][nj], rings[i + 1][nj], rings[i + 1][j]))
            f.material_index = mat_i
    bm.faces.new(list(reversed(rings[0]))).material_index = 1
    tip_v = bm.verts.new(Vector((0.63, -0.04, 0.70)))
    for j in range(segs_rad):
        nj = (j + 1) % segs_rad
        bm.faces.new((rings[-1][j], rings[-1][nj], tip_v)).material_index = 0

    return finish_mesh("Loot_Mammoth_Tusk", bm, [m_ivory, m_root], uv_scale=1.5)


def build_pouch_ui_mesh():
    bm = bmesh.new()
    m_hide = make_ps1_mat("Pouch_Goat", (0.80, 0.71, 0.54), (0.50, 0.41, 0.28), (0.92, 0.85, 0.69), pattern="fur", seed=601)
    m_leather = make_ps1_mat("Pouch_Strap", (0.42, 0.24, 0.13), (0.22, 0.12, 0.06), (0.58, 0.36, 0.20), pattern="leather", seed=602)
    m_bone = make_ps1_mat("Pouch_Toggle", (0.92, 0.86, 0.72), (0.60, 0.52, 0.38), (0.98, 0.94, 0.84), pattern="ivory", seed=603)

    # Rounded leather-and-goat-hide satchel body
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.34)
    for v in res["verts"]:
        v.co.x *= 1.08
        v.co.y *= 0.58
        v.co.z *= 0.92
        if v.co.z > 0.12:
            v.co.x *= 0.86
            v.co.z += 0.04
        v.co.z += 0.34
    for f in bm.faces:
        f.material_index = 0 if f.calc_center_median().z > 0.32 else 1

    # Draped leather flap over top-front
    add_cylinder_seg(bm, (-0.28, -0.18, 0.58), (0.28, -0.18, 0.58), 0.13, 0.13, segs=8, mat_idx=1)
    # Shoulder strap arch rising above pouch
    strap_pts = []
    for i in range(11):
        t = i / 10.0
        a = math.pi * t
        strap_pts.append((math.cos(a) * 0.28, 0.0, 0.56 + math.sin(a) * 0.44))
    for i in range(len(strap_pts) - 1):
        add_cylinder_seg(bm, strap_pts[i], strap_pts[i + 1], 0.048, 0.048, segs=6, mat_idx=1)
    # Bone toggle latch + leather cord on front
    add_cylinder_seg(bm, (-0.11, -0.27, 0.40), (0.11, -0.27, 0.40), 0.036, 0.026, segs=6, mat_idx=2)
    add_cylinder_seg(bm, (0.0, -0.25, 0.56), (0.0, -0.28, 0.40), 0.020, 0.020, segs=5, mat_idx=1)
    # Side wool trim tufts
    for side in (-1, 1):
        add_tuft_cone(bm, (side * 0.31, -0.06, 0.42), (side * 0.8, -0.2, -0.4), 0.075, 0.18, segs=5, mat_idx=0)
    return finish_mesh("UI_Hunter_Pouch", bm, [m_hide, m_leather, m_bone], uv_scale=2.0)


def _add_chest_cuirass_base(bm, mat_body, mat_trim, mat_lace, mat_accent, is_elder=False):
    # Broad prehistoric hunter torso armor silhouette (front faces -Y)
    segs_u = 10
    rings = []
    profile = [
        (0.06, 0.26, 0.16),
        (0.24, 0.31, 0.18),
        (0.46, 0.36, 0.20),
        (0.68, 0.39, 0.20),
        (0.84, 0.31, 0.16),
    ]
    for z, rx, ry in profile:
        row = []
        for iu in range(segs_u):
            a = (iu / float(segs_u)) * math.tau
            row.append(bm.verts.new((math.cos(a) * rx, math.sin(a) * ry, z)))
        rings.append(row)
    for ir in range(len(rings) - 1):
        for iu in range(segs_u):
            ni = (iu + 1) % segs_u
            f = bm.faces.new((rings[ir][iu], rings[ir][ni], rings[ir + 1][ni], rings[ir + 1][iu]))
            f.material_index = mat_trim if ir in (0, 3) else mat_body
    # Cap waist & collar rim
    bm.faces.new(list(reversed(rings[0]))).material_index = mat_trim
    bm.faces.new(rings[-1]).material_index = mat_body

    # Shoulder pauldrons
    for side in (-1, 1):
        add_cylinder_seg(bm, (side * 0.22, 0.0, 0.78), (side * 0.44, 0.0, 0.69), 0.145, 0.125, segs=8, mat_idx=mat_trim)
        # Jagged fur mantle tufts draping off shoulders
        for k in range(3):
            ox = side * (0.28 + k * 0.07)
            add_tuft_cone(bm, (ox, -0.10, 0.74 - k * 0.03), (side * 0.35, -0.25, -0.9), 0.068, 0.16, segs=5, mat_idx=mat_trim)

    # Rawhide waist belt & front cross-lacing
    add_cylinder_seg(bm, (0.0, 0.0, 0.19), (0.0, 0.0, 0.28), 0.335, 0.345, segs=10, mat_idx=mat_lace, cap=False)
    for k in range(3):
        zc = 0.36 + k * 0.13
        add_cylinder_seg(bm, (-0.10, -0.20, zc), (0.10, -0.20, zc + 0.08), 0.022, 0.022, segs=5, mat_idx=mat_lace)
        add_cylinder_seg(bm, (0.10, -0.20, zc), (-0.10, -0.20, zc + 0.08), 0.022, 0.022, segs=5, mat_idx=mat_lace)

    if is_elder:
        # Twin sweeping curved ivory tusk pauldrons crowning the Elder Tusk Armor!
        for side in (-1, 1):
            pts = []
            for i in range(8):
                t = i / 7.0
                pts.append((
                    side * (0.28 + t * 0.28),
                    -0.08 - math.sin(t * math.pi) * 0.14,
                    0.74 + math.pow(t, 1.4) * 0.34,
                ))
            for i in range(len(pts) - 1):
                r0 = 0.068 * (1.0 - (i / 7.0) * 0.72)
                r1 = 0.068 * (1.0 - ((i + 1) / 7.0) * 0.72)
                add_cylinder_seg(bm, pts[i], pts[i + 1], r0, r1, segs=7, mat_idx=mat_accent)
        # Central carved ivory breastplate medallion / clasp
        add_cylinder_seg(bm, (-0.11, -0.21, 0.56), (0.11, -0.21, 0.56), 0.055, 0.055, segs=6, mat_idx=mat_accent)
    else:
        # Warm stitched mammoth rib bone toggles across chest
        for zc in (0.44, 0.62):
            add_cylinder_seg(bm, (-0.16, -0.215, zc), (0.16, -0.215, zc), 0.028, 0.028, segs=6, mat_idx=mat_accent)


def build_armor_mammoth_ui_mesh():
    bm = bmesh.new()
    m_hide = make_ps1_mat("ArmorM_Hide", (0.48, 0.26, 0.14), (0.26, 0.13, 0.06), (0.64, 0.38, 0.21), pattern="fur", seed=701)
    m_trim = make_ps1_mat("ArmorM_Trim", (0.62, 0.39, 0.22), (0.38, 0.22, 0.12), (0.76, 0.51, 0.30), pattern="fur", seed=702)
    m_lace = make_ps1_mat("ArmorM_Lace", (0.24, 0.13, 0.07), (0.11, 0.05, 0.03), (0.38, 0.22, 0.12), pattern="rope", seed=703)
    m_bone = make_ps1_mat("ArmorM_Bone", (0.86, 0.78, 0.62), (0.56, 0.48, 0.36), (0.95, 0.89, 0.76), pattern="ivory", seed=704)
    _add_chest_cuirass_base(bm, 0, 1, 2, 3, is_elder=False)
    return finish_mesh("UI_Armor_Mammoth", bm, [m_hide, m_trim, m_lace, m_bone], uv_scale=1.9)


def build_armor_elder_ui_mesh():
    bm = bmesh.new()
    m_elder = make_ps1_mat("ArmorE_Hide", (0.20, 0.19, 0.21), (0.09, 0.08, 0.10), (0.78, 0.84, 0.90), pattern="elder_fur", seed=801)
    m_frost = make_ps1_mat("ArmorE_Frost", (0.78, 0.84, 0.90), (0.48, 0.54, 0.62), (0.96, 0.98, 1.00), pattern="fur", seed=802)
    m_strap = make_ps1_mat("ArmorE_Strap", (0.34, 0.22, 0.16), (0.18, 0.11, 0.08), (0.48, 0.34, 0.24), pattern="rope", seed=803)
    m_ivory = make_ps1_mat("ArmorE_Ivory", (0.94, 0.88, 0.72), (0.62, 0.52, 0.38), (1.00, 0.97, 0.88), pattern="ivory", seed=804)
    _add_chest_cuirass_base(bm, 0, 1, 2, 3, is_elder=True)
    return finish_mesh("UI_Armor_Elder", bm, [m_elder, m_frost, m_strap, m_ivory], uv_scale=1.8)


def export_glb(obj, filename):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    out_path = os.path.join(EXPORT_PROPS_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_yup=True,
    )
    godot_path = os.path.join(GODOT_PROPS_DIR, filename)
    shutil.copy2(out_path, godot_path)
    print(f"Exported GLB -> {filename} ({os.path.getsize(godot_path)} bytes)")


def render_icon(obj, out_name, rot_deg, zoom_pad=1.22, size=256):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.film_transparent = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.filter_size = 1.0

    # Temporarily rotate object for crisp icon angle
    prev_rot = obj.rotation_euler.copy()
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ')
    bpy.context.view_layer.update()

    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs, ys, zs = [p.x for p in pts], [p.y for p in pts], [p.z for p in pts]
    cx, cy, cz = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, (min(zs) + max(zs)) * 0.5
    span_x = max(0.05, max(xs) - min(xs))
    span_z = max(0.05, max(zs) - min(zs))
    ortho_sz = max(span_x, span_z) * zoom_pad

    cam_d = bpy.data.cameras.new("IconCam")
    cam_d.type = 'ORTHO'
    cam_d.ortho_scale = ortho_sz
    cam = bpy.data.objects.new("IconCam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = Vector((cx, cy - max(span_x, span_z) * 4.0 - 2.0, cz))
    cam.rotation_euler = (Vector((cx, cy, cz)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam

    world = bpy.data.worlds.new("IconWorld")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.96, 0.90, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.65

    lights = []
    def add_sun(name, loc, energy, color):
        ld = bpy.data.lights.new(name, type='SUN')
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector((cx, cy, cz)) - lo.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lo)
        lights.append((lo, ld))

    add_sun("Key", (cx - 2.5, cy - 3.0, cz + 2.8), 4.4, (1.0, 0.94, 0.84))
    add_sun("Rim", (cx + 2.8, cy + 1.8, cz + 1.6), 2.8, (0.94, 0.92, 0.86))
    add_sun("Fill", (cx + 2.0, cy - 2.4, cz - 1.5), 1.6, (0.82, 0.90, 1.0))

    out_path = os.path.join(UI_OUT_DIR, out_name)
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    print(f"Rendered UI icon -> {out_name} ({os.path.getsize(out_path)} bytes)")

    # Cleanup temp camera & lights
    obj.rotation_euler = prev_rot
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.cameras.remove(cam_d)
    for lo, ld in lights:
        bpy.data.objects.remove(lo, do_unlink=True)
        bpy.data.lights.remove(ld)
    scene.world = None
    bpy.data.worlds.remove(world)


def run_build(builder, glb_name, icon_name, rot_deg, zoom_pad=1.22):
    clear_scene()
    obj = builder()
    if glb_name:
        export_glb(obj, glb_name)
    render_icon(obj, icon_name, rot_deg, zoom_pad=zoom_pad, size=256)


def main():
    # 4 world loot .glb props + matching 256x256 transparent icons
    run_build(build_goat_hide,          "loot_goat_hide.glb",          "icon_goat_hide.png",          (-36.0, 18.0, -24.0), zoom_pad=1.18)
    run_build(build_mammoth_hide,       "loot_mammoth_hide.glb",       "icon_mammoth_hide.png",       (-36.0, 16.0, -22.0), zoom_pad=1.18)
    run_build(build_elder_mammoth_hide, "loot_elder_mammoth_hide.glb", "icon_elder_mammoth_hide.png", (-34.0, 18.0, -20.0), zoom_pad=1.18)
    run_build(build_mammoth_tusk,       "loot_mammoth_tusk.glb",       "icon_mammoth_tusk.png",       (12.0, -18.0,  22.0), zoom_pad=1.18)

    # 3 UI-only icons rendered from matching PS1 3D meshes
    run_build(build_pouch_ui_mesh,         None, "icon_pouch.png",         (8.0, -16.0, -20.0), zoom_pad=1.18)
    run_build(build_armor_mammoth_ui_mesh, None, "icon_armor_mammoth.png", (6.0, -10.0, -18.0), zoom_pad=1.18)
    run_build(build_armor_elder_ui_mesh,   None, "icon_armor_elder.png",   (6.0, -10.0, -18.0), zoom_pad=1.18)
    print("ALL HUNTING LOOT ASSETS & ICONS GENERATED SUCCESSFULLY.")


if __name__ == "__main__":
    main()
