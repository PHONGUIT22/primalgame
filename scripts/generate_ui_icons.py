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
    # Iconic Far Cry Primal ochre-amber splatter + faint prehistoric handprint!
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        ny = (y / (size - 1)) * 2.0 - 1.0
        for x in range(size):
            nx = (x / (size - 1)) * 2.0 - 1.0
            d = math.hypot(nx, ny)
            ang = math.atan2(ny, nx)
            n1 = fbm(nx * 4.2 + 5.0, ny * 4.2 + 1.0, seed=23)
            n2 = fbm(nx * 9.5 - 3.0, ny * 9.5 + 4.0, seed=37)
            splat = math.sin(ang * 9.0 + n1 * 5.0) * 0.08 + (n1 - 0.5) * 0.30
            a = smoothstep(0.96, 0.62, d + splat) * 0.90
            # Occasional splatter droplets outside ring
            if 0.68 < d < 0.98 and n2 > 0.72:
                a = max(a, smoothstep(0.98, 0.72, d) * 0.72)

            # Subtle brighter ochre handprint silhouette inside the splatter!
            u, v = nx * 1.08, ny * 1.08 + 0.06
            palm = math.hypot(u / 0.26, (v + 0.14) / 0.28) < 1.0
            fingers = False
            for fx, fy, flen, fang in (
                (-0.22, 0.16, 0.24,  0.24),
                (-0.08, 0.24, 0.30,  0.06),
                ( 0.07, 0.24, 0.29, -0.06),
                ( 0.20, 0.16, 0.23, -0.22),
                (-0.34,-0.02, 0.20,  0.72),
            ):
                ca, sa = math.cos(fang), math.sin(fang)
                du = (u - fx) * ca - (v - fy) * sa
                dv = (u - fx) * sa + (v - fy) * ca
                if math.hypot(du / 0.055, dv / flen) < 1.0:
                    fingers = True
                    break

            warm = 0.85 + (n1 - 0.5) * 0.22
            if palm or fingers:
                r = clamp01(0.95 * warm)
                g = clamp01(0.66 * warm)
                b = clamp01(0.22 * warm)
            else:
                r = clamp01(0.76 * warm)
                g = clamp01(0.45 * warm)
                b = clamp01(0.11 * warm)

            idx = (y * size + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = a
    save_rgba("wheel_select_bg.png", size, size, pixels)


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

    gen_meat_icon()
    gen_wheel_slot_bg()
    gen_wheel_select_bg()
    gen_wheel_banner_bg()
    print("DONE! All radial wheel UI icons & brush backgrounds generated.")


if __name__ == "__main__":
    main()
