import bpy
import math
import os
import random
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL PS1 — GENERATE FAR CRY PRIMAL-STYLE RADIAL WHEEL UI ICONS & BRUSH ART
# Outputs to demo_godot/assets/ui/:
#   - icon_spear.png        (real 3D angled transparent render of Stone Spear)
#   - icon_knife.png        (real 3D angled transparent render of Stone Knife)
#   - icon_stone.png        (real 3D angled transparent render of Loot Rock)
#   - icon_branch.png       (real 3D angled transparent render of Loot Branch)
#   - icon_meat.png         (painterly primal raw red meat slab + pale bone!)
#   - wheel_slot_bg.png     (smoky feathered charcoal brush circle)
#   - wheel_select_bg.png   (warm ochre-amber splatter + subtle handprint mark!)
#   - wheel_banner_bg.png   (horizontal distressed brush banner for item name)
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
UI_OUT = os.path.join(BASE_DIR, "demo_godot", "assets", "ui")
os.makedirs(UI_OUT, exist_ok=True)


def clamp01(v):
    return max(0.0, min(1.0, v))


def smoothstep(e0, e1, x):
    if abs(e1 - e0) < 1e-6:
        return 1.0 if x >= e1 else 0.0
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def value_noise(x, y, seed=0):
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)

    def h(a, b):
        n = math.sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453123
        return n - math.floor(n)

    return (
        (h(ix, iy) * (1 - fx) + h(ix + 1, iy) * fx) * (1 - fy)
        + (h(ix, iy + 1) * (1 - fx) + h(ix + 1, iy + 1) * fx) * fy
    )


def fbm(x, y, seed=0):
    return (
        value_noise(x, y, seed) * 0.55
        + value_noise(x * 2.1, y * 2.1, seed + 13) * 0.30
        + value_noise(x * 4.3, y * 4.3, seed + 29) * 0.15
    )


def save_rgba(name, w, h, pixels):
    img = bpy.data.images.new(name, width=w, height=h, alpha=True)
    img.pixels.foreach_set(pixels)
    img.filepath_raw = os.path.join(UI_OUT, name)
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    print(f"Saved UI asset -> {name} ({w}x{h})")


def render_glb_icon(glb_path, out_name, rot_deg, zoom_pad=1.22, size=256):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.film_transparent = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.filter_size = 1.0

    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    meshes = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    if not meshes:
        print(f"WARN: No mesh in {glb_path}")
        return

    # Parent meshes under an empty pivot & apply clean icon display rotation
    pivot = bpy.data.objects.new("IconPivot", None)
    scene.collection.objects.link(pivot)
    for m in meshes:
        m.parent = pivot
        for mat in m.data.materials:
            if mat and mat.use_nodes:
                for n in mat.node_tree.nodes:
                    if n.type == 'TEX_IMAGE':
                        n.interpolation = 'Closest'

    pivot.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ')
    bpy.context.view_layer.update()

    # Compute exact world bounding box in camera view (looking down +Y from -Y)
    pts = []
    for m in meshes:
        for corner in m.bound_box:
            pts.append(m.matrix_world @ Vector(corner))
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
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

    # Crisp rim-lit studio lighting so PS1 icons pop clearly over dark wheel!
    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.96, 0.88, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55

    def add_light(name, loc, energy, color):
        ld = bpy.data.lights.new(name, type='SUN')
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector((cx, cy, cz)) - lo.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lo)

    add_light("Key", (cx - 2.5, cy - 3.0, cz + 2.8), 4.2, (1.0, 0.93, 0.80))
    add_light("Rim", (cx + 2.5, cy + 1.8, cz + 1.5), 2.4, (0.95, 0.88, 0.72))
    add_light("Fill", (cx + 2.0, cy - 2.4, cz - 1.5), 1.4, (0.80, 0.88, 1.0))

    scene.render.filepath = os.path.join(UI_OUT, out_name)
    bpy.ops.render.render(write_still=True)
    print(f"Rendered 3D icon -> {out_name}")


def gen_meat_icon(size=256):
    # Classic Far Cry Primal raw red meat slab icon with pale ivory rib bone & glossy white highlight!
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        ny = (y / (size - 1)) * 2.0 - 1.0  # -1 bottom .. +1 top
        for x in range(size):
            nx = (x / (size - 1)) * 2.0 - 1.0  # -1 left .. +1 right
            # Rotate diagonally (~32 deg) like the reference screenshot!
            ca, sa = math.cos(math.radians(-32)), math.sin(math.radians(-32))
            u = nx * ca - ny * sa
            v = nx * sa + ny * ca
            n = fbm(u * 4.5 + 3.1, v * 4.5 - 1.7, seed=42)

            # Organic steak body (wider on right, tapered slightly toward bone end on left)
            w_env = 0.56 * (0.78 + 0.30 * math.sin((u + 0.5) * 2.2))
            d_body = math.hypot(u / 0.72, (v - 0.02) / max(0.18, w_env)) + (n - 0.5) * 0.16
            # Dark crusted outer outline
            if d_body < 0.96:
                edge = smoothstep(0.96, 0.84, d_body)
                # Bone core oval on left-bottom-ish center + pale outer rim fat!
                d_bone = math.hypot((u + 0.30) / 0.22, (v + 0.02) / 0.18) + (n - 0.5) * 0.08
                d_rim = d_body
                if d_bone < 0.78:
                    # Ivory marrow bone
                    sh = 0.82 + (0.78 - d_bone) * 0.24 + (n - 0.5) * 0.12
                    col = (min(1.0, sh * 1.02), min(1.0, sh * 0.95), min(1.0, sh * 0.84))
                elif d_bone < 0.96:
                    col = (0.36, 0.26, 0.20)
                elif d_rim > 0.74:
                    # Thin pale marbled fat / dark seared edge around red meat
                    fat_t = smoothstep(0.95, 0.78, d_rim)
                    col = (0.68 + 0.20 * fat_t, 0.20 + 0.26 * fat_t, 0.18 + 0.22 * fat_t)
                    if d_rim > 0.86:
                        col = (col[0] * 0.58, col[1] * 0.48, col[2] * 0.48)
                else:
                    # Rich crimson primal raw meat with subtle white marbling streak
                    marb = smoothstep(0.66, 0.80, fbm(u * 9.0 + 1.2, v * 5.0 - 2.3, seed=77))
                    hi = smoothstep(0.32, -0.05, v) * 0.16
                    col = (
                        clamp01(0.68 + n * 0.22 + marb * 0.28 + hi),
                        clamp01(0.08 + n * 0.09 + marb * 0.48 + hi * 0.4),
                        clamp01(0.11 + n * 0.08 + marb * 0.44 + hi * 0.4),
                    )
                idx = (y * size + x) * 4
                pixels[idx] = col[0]
                pixels[idx + 1] = col[1]
                pixels[idx + 2] = col[2]
                pixels[idx + 3] = edge
    save_rgba("icon_meat.png", size, size, pixels)


def gen_wheel_slot_bg(size=256):
    # Smoky dark feathered brush circle (matches unselected slots in Far Cry Primal wheel!)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        ny = (y / (size - 1)) * 2.0 - 1.0
        for x in range(size):
            nx = (x / (size - 1)) * 2.0 - 1.0
            d = math.hypot(nx, ny)
            ang = math.atan2(ny, nx)
            n = fbm(nx * 3.8 + 2.0, ny * 3.8 - 1.5, seed=11)
            bristle = math.sin(ang * 14.0 + n * 4.0) * 0.04
            alpha = smoothstep(0.92, 0.56, d + (n - 0.5) * 0.26 + bristle) * 0.58
            idx = (y * size + x) * 4
            pixels[idx] = 0.06
            pixels[idx + 1] = 0.05
            pixels[idx + 2] = 0.04
            pixels[idx + 3] = alpha
    save_rgba("wheel_slot_bg.png", size, size, pixels)


def gen_wheel_select_bg(size=256):
    # Refined weathered bone-parchment & smoked ash selection halo (zero garish cartoon orange!)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        ny = (y / (size - 1)) * 2.0 - 1.0
        for x in range(size):
            nx = (x / (size - 1)) * 2.0 - 1.0
            d = math.hypot(nx, ny)
            ang = math.atan2(ny, nx)
            n1 = fbm(nx * 4.2 + 5.0, ny * 4.2 + 1.0, seed=23)
            n2 = fbm(nx * 9.0 - 2.0, ny * 9.0 + 3.0, seed=41)
            edge_n = math.sin(ang * 10.0 + n1 * 4.5) * 0.045 + (n1 - 0.5) * 0.22
            eff_d = d + edge_n

            # Soft radial charcoal-smoke body + subtle warm pale bone/ash ring whisper
            body_a = smoothstep(0.92, 0.44, eff_d) * 0.72
            ring_w = math.exp(-((eff_d - 0.66) * 7.5) ** 2) * (0.48 + n2 * 0.22)
            center_glow = smoothstep(0.68, 0.05, d) * 0.28
            a = clamp01(body_a + ring_w * 0.35)

            # Weathered charcoal base -> muted warm ivory/parchment highlight (cohesive with Special Elite!)
            warm = 0.88 + (n1 - 0.5) * 0.16
            r = clamp01((0.16 + center_glow * 0.56 + ring_w * 0.54) * warm)
            g = clamp01((0.15 + center_glow * 0.51 + ring_w * 0.49) * warm)
            b = clamp01((0.13 + center_glow * 0.38 + ring_w * 0.36) * warm)

            idx = (y * size + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = a
    save_rgba("wheel_select_bg.png", size, size, pixels)


def render_torch_icon(out_name="icon_torch.png", size=256):
    # Genuine 3D sculpted Stone Age Torch rendered cleanly in Blender EEVEE!
    import bmesh
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.film_transparent = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    def make_mat(name, col, rough=0.95, emit_col=None, emit_str=0.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.0
        if emit_col and emit_str > 0.0:
            bsdf.inputs["Emission Color"].default_value = (*emit_col, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emit_str
        return m

    m_wood = make_mat("TorchWood", (0.19, 0.11, 0.06), 0.96)
    m_wrap = make_mat("TorchLeather", (0.36, 0.22, 0.12), 0.94)
    m_char = make_mat("TorchChar", (0.06, 0.04, 0.03), 0.98, (0.35, 0.08, 0.01), 0.35)
    m_ember = make_mat("TorchEmber", (0.86, 0.26, 0.04), 0.94, (0.88, 0.30, 0.05), 1.45)
    m_core = make_mat("TorchCore", (0.98, 0.72, 0.24), 0.94, (1.0, 0.78, 0.30), 2.10)

    pivot = bpy.data.objects.new("TorchPivot", None)
    scene.collection.objects.link(pivot)

    rng = random.Random(707)

    # 1. Gnarled wooden shaft
    bm = bmesh.new()
    segs, rings = 10, 12
    ring_verts = []
    for r_i in range(rings):
        t = r_i / (rings - 1)
        z = -0.75 + t * 1.12
        rad = 0.055 + t * 0.038 + math.sin(t * 9.0) * 0.006
        ox = math.sin(t * 4.2) * 0.028
        oy = math.cos(t * 3.1) * 0.018
        rv = []
        for s_i in range(segs):
            a = s_i * math.tau / segs
            jr = rad * (0.90 + 0.20 * rng.random())
            rv.append(bm.verts.new((ox + math.cos(a) * jr, oy + math.sin(a) * jr, z)))
        ring_verts.append(rv)
    for r_i in range(rings - 1):
        for s_i in range(segs):
            sn = (s_i + 1) % segs
            bm.faces.new((ring_verts[r_i][s_i], ring_verts[r_i][sn], ring_verts[r_i + 1][sn], ring_verts[r_i + 1][s_i]))
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    me = bpy.data.meshes.new("Shaft")
    bm.to_mesh(me); bm.free()
    o_shaft = bpy.data.objects.new("Shaft", me)
    o_shaft.data.materials.append(m_wood)
    o_shaft.parent = pivot
    scene.collection.objects.link(o_shaft)

    # 2. Bound leather/hide wrapping bands around neck
    for band_i, bz in enumerate((0.12, 0.22, 0.31)):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.095 + band_i * 0.012, minor_radius=0.028, location=(0.01, 0.0, bz))
        tb = bpy.context.active_object
        tb.rotation_euler = (math.radians(8 * (1 if band_i % 2 == 0 else -1)), math.radians(10), 0)
        tb.data.materials.append(m_wrap)
        tb.parent = pivot

    # 3. Charred pitch-soaked head bulb with organic lumpiness
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.145, location=(0.01, 0.0, 0.44))
    head = bpy.context.active_object
    head.scale = (1.0, 1.0, 1.28)
    for v in head.data.vertices:
        v.co *= (0.88 + 0.24 * rng.random())
    head.data.materials.append(m_char)
    head.parent = pivot

    # 4. Sculpted curved natural flame wisps rising from charred head
    for f_i, (fx, fy, fz, sx, sz, tilt_x, mat) in enumerate((
        ( 0.00, 0.00, 0.72, 0.13, 0.32,  0.08, m_ember),
        (-0.04, 0.02, 0.66, 0.09, 0.24, -0.18, m_ember),
        ( 0.04,-0.02, 0.68, 0.08, 0.22,  0.22, m_ember),
        ( 0.00, 0.01, 0.64, 0.075, 0.20, 0.04, m_core),
    )):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=10, radius=1.0, location=(fx, fy, fz))
        fl = bpy.context.active_object
        for v in fl.data.vertices:
            t_up = clamp01((v.co.z + 1.0) * 0.5)
            taper = (1.0 - t_up) ** 0.72 * (0.55 + 0.75 * math.sin(t_up * math.pi))
            sway = math.sin(t_up * 3.8 + f_i * 1.4) * 0.25 * t_up
            v.co.x = v.co.x * sx * taper + sway * sx
            v.co.y = v.co.y * sx * taper
            v.co.z = v.co.z * sz
        fl.rotation_euler = (0, tilt_x, 0)
        fl.data.materials.append(mat)
        fl.parent = pivot

    pivot.rotation_euler = Euler((math.radians(8), math.radians(38), math.radians(12)), 'XYZ')
    bpy.context.view_layer.update()

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = 'ORTHO'
    cam_d.ortho_scale = 2.05
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = Vector((0.02, -4.5, 0.12))
    cam.rotation_euler = (Vector((0.02, 0.0, 0.12)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam

    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.94, 0.85, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45

    for lname, loc, en, col in (
        ("Key", (-2.0, -3.2, 2.5), 4.0, (1.0, 0.92, 0.80)),
        ("Rim", ( 2.4,  1.6, 1.8), 2.6, (1.0, 0.78, 0.52)),
    ):
        ld = bpy.data.lights.new(lname, type='SUN')
        ld.energy = en; ld.color = col
        lo = bpy.data.objects.new(lname, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector((0, 0, 0.1)) - lo.location).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lo)

    scene.render.filepath = os.path.join(UI_OUT, out_name)
    bpy.ops.render.render(write_still=True)
    print(f"Rendered 3D torch icon -> {out_name}")


def gen_wheel_banner_bg(w=512, h=96):
    # Distressed dark center brush ribbon with thin crisp white top/bottom scratches!
    pixels = [0.0] * (w * h * 4)
    for y in range(h):
        v = (y / (h - 1)) * 2.0 - 1.0
        for x in range(w):
            u = (x / (w - 1)) * 2.0 - 1.0
            n = fbm(u * 6.0 + 1.1, v * 5.0 - 0.7, seed=55)
            horiz_fade = smoothstep(1.0, 0.42, abs(u))
            vert_fade = smoothstep(0.98, 0.62, abs(v) + (n - 0.5) * 0.14)
            alpha = horiz_fade * vert_fade * 0.62
            r, g, b = 0.08, 0.06, 0.05
            # Crisp thin white horizontal brush scratch borders near top & bottom
            edge_dist = min(abs(abs(v) - 0.74), 1.0)
            if edge_dist < 0.045 and abs(u) < 0.86:
                line_a = smoothstep(0.045, 0.01, edge_dist) * smoothstep(0.88, 0.25, abs(u)) * (0.55 + n * 0.45)
                r = r * (1 - line_a) + 0.96 * line_a
                g = g * (1 - line_a) + 0.93 * line_a
                b = b * (1 - line_a) + 0.86 * line_a
                alpha = max(alpha, line_a * 0.85)
            idx = (y * w + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = alpha
    save_rgba("wheel_banner_bg.png", w, h, pixels)


def main():
    render_glb_icon(os.path.join(BASE_DIR, "demo_godot", "assets", "weapons", "weapon_stone_spear.glb"), "icon_spear.png",  (0, 42, 0),  zoom_pad=1.18)
    render_glb_icon(os.path.join(BASE_DIR, "demo_godot", "assets", "weapons", "weapon_stone_knife.glb"), "icon_knife.png",  (0, 36, 0),  zoom_pad=1.22)
    render_glb_icon(os.path.join(BASE_DIR, "demo_godot", "assets", "props",   "loot_rock.glb"),          "icon_stone.png",  (18, 28, 35), zoom_pad=1.30)
    render_glb_icon(os.path.join(BASE_DIR, "demo_godot", "assets", "props",   "loot_branch.glb"),        "icon_branch.png", (16, 48, 22), zoom_pad=1.22)
    render_glb_icon(os.path.join(BASE_DIR, "demo_godot", "assets", "props",   "prop_sleeping_mat.glb"),  "icon_mat.png",    (52, 24, 34), zoom_pad=1.24)
    render_torch_icon("icon_torch.png")

    gen_meat_icon()
    gen_wheel_slot_bg()
    gen_wheel_select_bg()
    gen_wheel_banner_bg()
    print("DONE! All radial wheel UI icons & brush backgrounds generated.")


if __name__ == "__main__":
    main()
