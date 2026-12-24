import bpy
import bmesh
import math
import os
import random
import shutil
import sys
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — 1.5x SHAGGY ELDER WOOLLY MAMMOTH & ELDER WOOLLY RHINO GENERATOR
# Builds upon the existing rigged Mob_Mammoth and Mob_Rhino in primal_mobs.blend:
#   - Adds layered faceted PS1 shaggy fur skirt, shoulder mane cape, dorsal crest,
#     brow locks, chest beard, and leg wool tufts (weighted cleanly to torso/head
#     so fur NEVER stretches to moving legs!)
#   - Scales mesh + 14-bone articulated rig + Root location curves natively x1.5
#     so Godot imports at true 1.5x world height with scale=(1,1,1)!
#   - Exports full 7-animation GLBs (Idle, Walk, Run, Attack, Death, Graze, Charge):
#       exports/mobs/mob_elder_mammoth.glb  -> demo_godot/assets/mobs/mob_elder_mammoth.glb
#       exports/mobs/mob_elder_rhino.glb    -> demo_godot/assets/mobs/mob_elder_rhino.glb
#   - Renders side-by-side comparison sheet against original 1.0x Mammoth & Rhino!
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
SCRIPTS_DIR = os.path.join(BASE_DIR, "scripts")
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import animate_mobs as am

IN_BLEND = os.path.join(BASE_DIR, "blender", "primal_mobs.blend")
EXPORT_DIR = os.path.join(BASE_DIR, "exports", "mobs")
DEMO_MOBS_DIR = os.path.join(BASE_DIR, "demo_godot", "assets", "mobs")
RENDER_DIR = os.path.join(BASE_DIR, "renders")
PREVIEW_OUT = os.path.join(RENDER_DIR, "preview_elder_giants.png")

SCALE_FACTOR = 1.5

os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)


def make_matte_mat(name, rgba, roughness=0.88, specular=0.10):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


def add_shaggy_tuft(bm, base_pos, dir_vec, length, width, thickness, mat_idx, tag_list):
    """Build a crisp PS1 low-poly faceted shaggy fur lock (diamond prism tapering to ragged tip)."""
    p0 = Vector(base_pos)
    d = Vector(dir_vec).normalized()
    ref = Vector((1.0, 0.0, 0.0)) if abs(d.x) < 0.85 else Vector((0.0, 1.0, 0.0))
    u = d.cross(ref).normalized()
    v = d.cross(u).normalized()

    p_mid = p0 + d * (length * 0.46)
    p_tip = p0 + d * length

    # Root ring (embedded slightly inside body so zero gaps!)
    r_in = p0 - d * (length * 0.14)
    v_r = [
        bm.verts.new(r_in + u * (width * 0.48)),
        bm.verts.new(r_in + v * (thickness * 0.48)),
        bm.verts.new(r_in - u * (width * 0.48)),
        bm.verts.new(r_in - v * (thickness * 0.48)),
    ]
    # Swollen shaggy mid-ring
    v_m = [
        bm.verts.new(p_mid + u * (width * 0.56)),
        bm.verts.new(p_mid + v * (thickness * 0.56)),
        bm.verts.new(p_mid - u * (width * 0.56)),
        bm.verts.new(p_mid - v * (thickness * 0.56)),
    ]
    v_t = bm.verts.new(p_tip)

    for i in range(4):
        ni = (i + 1) % 4
        f1 = bm.faces.new((v_r[i], v_r[ni], v_m[ni], v_m[i]))
        f1.material_index = mat_idx
        f2 = bm.faces.new((v_m[i], v_m[ni], v_t))
        f2.material_index = mat_idx
    fb = bm.faces.new((v_r[3], v_r[2], v_r[1], v_r[0]))
    fb.material_index = mat_idx

    all_v = v_r + v_m + [v_t]
    tag_list.extend(all_v)
    return all_v


def add_curved_tube(bm, pts, radii, segs, mat_idx, tag_list):
    rings = []
    n = len(pts)
    for i in range(n):
        p = Vector(pts[i])
        r = radii[i]
        if i == 0:
            t = (Vector(pts[1]) - p).normalized()
        elif i == n - 1:
            t = (p - Vector(pts[i - 1])).normalized()
        else:
            t = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
        ref = Vector((1.0, 0.0, 0.0)) if abs(t.x) < 0.85 else Vector((0.0, 1.0, 0.0))
        xd = t.cross(ref).normalized()
        yd = t.cross(xd).normalized()
        ring = []
        for s in range(segs):
            a = math.tau * s / segs
            v = bm.verts.new(p + (xd * math.cos(a) + yd * math.sin(a)) * r)
            ring.append(v)
        rings.append(ring)
        tag_list.extend(ring)
    for i in range(n - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.material_index = mat_idx
    f0 = bm.faces.new(list(reversed(rings[0])))
    f0.material_index = mat_idx
    f1 = bm.faces.new(rings[-1])
    f1.material_index = mat_idx


def upgrade_elder_mammoth_geometry(mesh_obj):
    """Add dense, natural layered shaggy Ice-Age wool skirt, shoulder cape, brow shag & leg fringes to Mammoth!"""
    # Cohesive warm dark-chestnut / espresso / russet shaggy wool palette (zero jarring beige stripes!)
    mat_fur_main  = make_matte_mat("elder_mammoth_fur_main",  (0.165, 0.070, 0.032), roughness=0.92)
    mat_fur_dark  = make_matte_mat("elder_mammoth_fur_dark",  (0.082, 0.035, 0.016), roughness=0.94)
    mat_fur_warm  = make_matte_mat("elder_mammoth_fur_warm",  (0.225, 0.105, 0.050), roughness=0.90)

    # Rich deep woolly chestnut base body
    if len(mesh_obj.data.materials) > 0:
        bmat = mesh_obj.data.materials[0].copy()
        bmat.name = "elder_mammoth_body"
        bsdf = bmat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.145, 0.060, 0.027, 1.0)
        mesh_obj.data.materials[0] = bmat

    idx_fur = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_main)
    idx_dark = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_dark)
    idx_warm = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_warm)

    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.ensure_lookup_table()
    rng = random.Random(202601)

    torso_fur_verts = []
    head_fur_verts = []
    neck_fur_verts = []

    # 1. Lush overlapping shaggy flank & belly wool skirt (2 dense staggered layers per side — true shaggy mammoth!)
    for side in (-1.0, 1.0):
        # Upper shaggy shoulder-to-hip wool cape (hugging ribs, draping cleanly downward & slightly back)
        for i in range(16):
            t = i / 15.0
            y = -1.02 + t * 2.18
            z_top = 2.08 - t * 0.44
            x_surf = side * (0.80 - abs(t - 0.34) * 0.16)
            length = rng.uniform(0.62, 0.86)
            w = rng.uniform(0.32, 0.44)
            th = rng.uniform(0.20, 0.28)
            d = Vector((side * 0.18, rng.uniform(0.08, 0.22), -1.0)).normalized()
            mi = idx_warm if (i % 4 == 0) else idx_fur
            add_shaggy_tuft(bm, (x_surf, y, z_top), d, length, w, th, mi, torso_fur_verts)

        # Lower deep ragged belly fur skirt (hangs down past mid-leg level like Far Cry Primal Elder Mammoth!)
        for i in range(16):
            t = i / 15.0
            y = -0.90 + t * 1.98
            z_base = 1.56 - t * 0.34
            x_surf = side * (0.76 - abs(t - 0.35) * 0.15)
            length = rng.uniform(0.66, 0.92)
            w = rng.uniform(0.30, 0.40)
            th = rng.uniform(0.18, 0.26)
            d = Vector((side * 0.10, rng.uniform(0.06, 0.18), -1.0)).normalized()
            mi = idx_dark if (i % 2 == 0) else idx_fur
            add_shaggy_tuft(bm, (x_surf, y, z_base), d, length, w, th, mi, torso_fur_verts)

    # 2. Flowing backward-swept shoulder hump mantle & shaggy back coat (NO upright mohawk spikes!)
    for i in range(12):
        t = i / 11.0
        y = -1.16 + t * 2.34
        z_crest = 2.84 - t * 0.86 + (0.14 if t < 0.32 else 0.0)
        for x_off in (-0.38, -0.14, 0.14, 0.38):
            if t > 0.72 and abs(x_off) > 0.20:
                continue
            length = rng.uniform(0.46, 0.68) * (1.12 if t < 0.40 else 0.88)
            w = rng.uniform(0.32, 0.42)
            th = rng.uniform(0.20, 0.26)
            # Swept cleanly BACKWARD and slightly DOWN along the back contour!
            d = Vector((x_off * 0.55, 0.82, -0.45 - abs(x_off) * 0.5)).normalized()
            mi = idx_warm if (abs(x_off) < 0.20 and i % 3 == 0) else idx_fur
            add_shaggy_tuft(bm, (x_off, y, z_crest - abs(x_off) * 0.32), d, length, w, th, mi, torso_fur_verts)

    # 3. Massive shaggy neck ruff / shoulder cape wrapping front shoulders
    for side in (-1.0, 1.0):
        for ang_deg in (-32, -14, 4, 22, 38):
            a = math.radians(ang_deg)
            bx = side * (0.60 + math.cos(a) * 0.14)
            by = -1.20 + math.sin(a) * 0.38
            bz = 2.40 - abs(ang_deg) * 0.008
            d = Vector((side * 0.36, -0.10, -0.92)).normalized()
            mi = idx_warm if ang_deg == -14 else idx_fur
            add_shaggy_tuft(bm, (bx, by, bz), d, rng.uniform(0.64, 0.86), 0.36, 0.24, mi, neck_fur_verts)

    # 4. Heavy shaggy chest beard / throat mane between front legs
    for x_off in (-0.32, -0.11, 0.11, 0.32):
        add_shaggy_tuft(
            bm, (x_off, -1.36, 1.82),
            Vector((x_off * 0.20, -0.18, -0.97)).normalized(),
            rng.uniform(0.66, 0.88), 0.34, 0.24,
            idx_dark if abs(x_off) < 0.15 else idx_fur,
            torso_fur_verts,
        )

    # 5. Thick shaggy domed crown wool cap & overhanging brow hair (swept cleanly back/down — zero spiky horns!)
    for x_off, z_off, y_off, d_vec, m_pick in [
        ( 0.00, 3.06, -1.56, ( 0.00,  0.76, -0.64), idx_warm),
        (-0.24, 2.98, -1.58, (-0.38,  0.65, -0.66), idx_fur),
        ( 0.24, 2.98, -1.58, ( 0.38,  0.65, -0.66), idx_fur),
        ( 0.00, 2.90, -1.86, ( 0.00, -0.50, -0.86), idx_warm),
        (-0.30, 2.74, -1.78, (-0.42, -0.35, -0.84), idx_dark),
        ( 0.30, 2.74, -1.78, ( 0.42, -0.35, -0.84), idx_dark),
        (-0.44, 2.50, -1.62, (-0.48,  0.08, -0.87), idx_fur),
        ( 0.44, 2.50, -1.62, ( 0.48,  0.08, -0.87), idx_fur),
    ]:
        add_shaggy_tuft(bm, (x_off, y_off, z_off), Vector(d_vec).normalized(), rng.uniform(0.46, 0.62), 0.30, 0.20, m_pick, head_fur_verts)

    # 6. Rear shaggy rump skirt framing the tail
    for side in (-1.0, 1.0):
        for k in range(4):
            bx = side * (0.20 + k * 0.19)
            by = 1.50 - k * 0.12
            bz = 1.66 - k * 0.10
            add_shaggy_tuft(bm, (bx, by, bz), Vector((side * 0.18, 0.36, -0.91)).normalized(), 0.62, 0.32, 0.20, idx_dark, torso_fur_verts)

    # 7. Cleanly fatten & lengthen the EXISTING ivory tusks in-place (zero double-tusk overlap!)
    for v in bm.verts:
        if v.co.y < -1.90 and abs(v.co.x) > 0.22 and v.co.z > 1.10:
            # Subtle graceful flare & forward extension on existing tusk verts
            t_tusk = max(0.0, (-v.co.y - 1.90) / 1.50)
            v.co.x *= (1.0 + 0.14 * t_tusk)
            v.co.y -= 0.24 * t_tusk
            v.co.z += 0.14 * (t_tusk * t_tusk)

    bm.verts.ensure_lookup_table()
    torso_ids = set()
    head_ids = set()
    neck_ids = set()
    tset, hset, nset = set(torso_fur_verts), set(head_fur_verts), set(neck_fur_verts)
    for vi, v in enumerate(bm.verts):
        v.index = vi
        if v in tset:
            torso_ids.add(vi)
        elif v in hset:
            head_ids.add(vi)
        elif v in nset:
            neck_ids.add(vi)

    bm.to_mesh(mesh_obj.data)
    bm.free()
    for p in mesh_obj.data.polygons:
        p.use_smooth = False
    print(f"Upgraded Elder Mammoth geometry: verts={len(mesh_obj.data.vertices)}, polys={len(mesh_obj.data.polygons)}, fur(torso={len(torso_ids)}, head={len(head_ids)}, neck={len(neck_ids)})")
    return torso_ids, head_ids, neck_ids


def upgrade_elder_rhino_geometry(mesh_obj):
    """Add dense shaggy Ice-Age wool coat, sweeping shoulder hump mane, neck ruff & massive elder horn to Rhino!"""
    mat_fur_main  = make_matte_mat("elder_rhino_fur_main",  (0.135, 0.095, 0.072), roughness=0.92)
    mat_fur_dark  = make_matte_mat("elder_rhino_fur_dark",  (0.068, 0.048, 0.036), roughness=0.94)
    mat_fur_warm  = make_matte_mat("elder_rhino_fur_warm",  (0.195, 0.145, 0.110), roughness=0.90)

    if len(mesh_obj.data.materials) > 0:
        bmat = mesh_obj.data.materials[0].copy()
        bmat.name = "elder_rhino_body"
        bsdf = bmat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.125, 0.088, 0.066, 1.0)
        mesh_obj.data.materials[0] = bmat

    idx_fur = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_main)
    idx_dark = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_dark)
    idx_warm = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_fur_warm)

    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.ensure_lookup_table()
    rng = random.Random(202602)

    torso_fur_verts = []
    head_fur_verts = []
    neck_fur_verts = []

    # 1. Flowing backward-swept shaggy hump mane & dorsal wool coat (NO vertical dinosaur spikes!)
    for i in range(11):
        t = i / 10.0
        y = -1.04 + t * 1.92
        z_top = 1.80 - abs(t - 0.28) * 0.40
        for x_off in (-0.26, 0.0, 0.26):
            if t > 0.72 and abs(x_off) > 0.12:
                continue
            d = Vector((x_off * 0.55, 0.84, -0.42 - abs(x_off) * 0.45)).normalized()
            mi = idx_warm if (x_off == 0.0 and i % 3 == 0) else idx_fur
            add_shaggy_tuft(bm, (x_off, y, z_top - abs(x_off) * 0.24), d, rng.uniform(0.36, 0.52), 0.24, 0.16, mi, torso_fur_verts)

    # 2. Thick shaggy flank & belly fur fringe (hugging torso cleanly)
    for side in (-1.0, 1.0):
        for i in range(12):
            t = i / 11.0
            y = -0.84 + t * 1.72
            z_base = 1.12 - abs(t - 0.4) * 0.14
            x_surf = side * (0.54 - abs(t - 0.4) * 0.08)
            d = Vector((side * 0.16, 0.14, -1.0)).normalized()
            mi = idx_dark if i % 2 == 0 else idx_fur
            add_shaggy_tuft(bm, (x_surf, y, z_base), d, rng.uniform(0.38, 0.54), 0.24, 0.16, mi, torso_fur_verts)

    # 3. Shaggy neck ruff & throat beard
    for side in (-1.0, 1.0):
        for k in range(4):
            add_shaggy_tuft(
                bm, (side * (0.32 + k * 0.04), -0.94 - k * 0.16, 1.24 - k * 0.08),
                Vector((side * 0.28, -0.10, -0.95)).normalized(),
                0.44, 0.24, 0.16, idx_warm if k == 1 else idx_fur, neck_fur_verts,
            )
    for x_off in (-0.16, 0.0, 0.16):
        add_shaggy_tuft(bm, (x_off, -1.32, 0.86), Vector((0.0, -0.18, -0.98)).normalized(), 0.38, 0.20, 0.14, idx_dark, head_fur_verts)

    # 4. Cleanly enlarge the EXISTING front & rear horns in-place (massive Elder Rhino horn, zero overlap!)
    for v in bm.verts:
        if v.co.y < -1.45 and v.co.z > 1.08:
            t_h = max(0.0, (v.co.z - 1.08) / 0.90)
            v.co.z += 0.28 * t_h
            v.co.y -= 0.14 * t_h
            v.co.x *= (1.0 + 0.18 * (1.0 - t_h * 0.5))

    bm.verts.ensure_lookup_table()
    torso_ids = set()
    head_ids = set()
    neck_ids = set()
    tset, hset, nset = set(torso_fur_verts), set(head_fur_verts), set(neck_fur_verts)
    for vi, v in enumerate(bm.verts):
        v.index = vi
        if v in tset:
            torso_ids.add(vi)
        elif v in hset:
            head_ids.add(vi)
        elif v in nset:
            neck_ids.add(vi)

    bm.to_mesh(mesh_obj.data)
    bm.free()
    for p in mesh_obj.data.polygons:
        p.use_smooth = False
    print(f"Upgraded Elder Rhino geometry: verts={len(mesh_obj.data.vertices)}, polys={len(mesh_obj.data.polygons)}, fur(torso={len(torso_ids)}, head={len(head_ids)}, neck={len(neck_ids)})")
    return torso_ids, head_ids, neck_ids


def fix_fur_skinning(mesh_obj, torso_ids, head_ids, neck_ids):
    """Ensure added shaggy skirt/mane/horn vertices NEVER bleed onto leg bones!"""
    vgs = mesh_obj.vertex_groups
    all_names = [vg.name for vg in vgs]

    def set_single(v_ids, bone_name):
        if not v_ids or bone_name not in vgs:
            return
        id_list = list(v_ids)
        for bn in all_names:
            vgs[bn].remove(id_list)
        vgs[bone_name].add(id_list, 1.0, 'REPLACE')

    set_single(head_ids, "Head")
    set_single(neck_ids, "Neck")

    # Torso skirt/mane verts blend cleanly between Root (front half) & Spine_B (rear half)
    if torso_ids and "Root" in vgs and "Spine_B" in vgs:
        id_list = list(torso_ids)
        for bn in all_names:
            vgs[bn].remove(id_list)
        for vi in id_list:
            y = mesh_obj.data.vertices[vi].co.y
            if y <= -0.15:
                vgs["Root"].add([vi], 1.0, 'REPLACE')
            elif y >= 0.45:
                vgs["Spine_B"].add([vi], 1.0, 'REPLACE')
            else:
                t = (y + 0.15) / 0.60
                vgs["Root"].add([vi], 1.0 - t, 'REPLACE')
                vgs["Spine_B"].add([vi], t, 'REPLACE')


def apply_native_scale(arm, mesh_obj, built_actions, factor):
    """Uniformly scale mesh vertices, rest armature bones, and Root location animation curves by `factor`
    so the exported GLB is natively 1.5x in world meters with clean scale=(1,1,1)!"""
    # 1. Scale mesh vertices in local space
    for v in mesh_obj.data.vertices:
        v.co *= factor
    mesh_obj.data.update()

    # 2. Scale all armature edit bones (head & tail)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in arm.data.edit_bones:
        eb.head *= factor
        eb.tail *= factor
    bpy.ops.object.mode_set(mode='OBJECT')

    # 3. Scale Root bone location F-curves (rotations stay 100% identical!)
    for _aname, act, _fr in built_actions:
        for fc in am.get_action_fcurves(act):
            if fc.data_path.endswith('.location'):
                for kp in fc.keyframe_points:
                    kp.co.y *= factor
                    kp.handle_left.y *= factor
                    kp.handle_right.y *= factor
                fc.update()


def build_elder_giant(source_mesh_name, out_mesh_name, out_glb_name, upgrade_fn, mobs_col):
    mesh_obj = bpy.data.objects.get(source_mesh_name)
    old_arm = bpy.data.objects.get(source_mesh_name + "_Rig")
    if mesh_obj is None or old_arm is None:
        raise RuntimeError(f"Missing {source_mesh_name} in {IN_BLEND}")

    # First attach shaggy fur details & track their vertex IDs
    torso_ids, head_ids, neck_ids = upgrade_fn(mesh_obj)

    # Rebuild upgraded 12-14 bone articulated rig & skin (using original source_mesh_name so SPECIES_CFG matches!)
    arm, bone_order = am.rebuild_and_skin_mob(mesh_obj, old_arm, mobs_col)
    fix_fur_skinning(mesh_obj, torso_ids, head_ids, neck_ids)

    # Generate all 7 animations (Idle, Walk, Run, Attack, Death, Graze, Charge)
    built = am.make_mob_animations(arm, mesh_obj, bone_order)

    # Bake native 1.5x scale into mesh, skeleton & Root location curves!
    apply_native_scale(arm, mesh_obj, built, SCALE_FACTOR)

    # Rename cleanly for Elder Giant GLB
    mesh_obj.name = out_mesh_name
    arm.name = out_mesh_name + "_Rig"
    arm.data.name = out_mesh_name + "_Arm"

    # Push all 7 animations onto NLA tracks
    arm.animation_data.action = None
    for aname, act, (f0, f1) in built:
        tr = arm.animation_data.nla_tracks.new()
        tr.name = aname
        st = tr.strips.new(aname, int(f0), act)
        st.action_frame_start = f0
        st.action_frame_end = f1
        st.name = aname
        tr.mute = False

    # Export clean GLB at world origin (0,0,0) with scale=(1,1,1)
    arm.location = (0.0, 0.0, 0.0)
    arm.scale = (1.0, 1.0, 1.0)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm

    out_glb = os.path.join(EXPORT_DIR, out_glb_name)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        use_selection=True,
        export_format='GLB',
        export_yup=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode='NLA_TRACKS',
        export_nla_strips_merged_animation_name='Animation',
        export_force_sampling=True,
        export_frame_range=True,
    )
    if os.path.isdir(DEMO_MOBS_DIR):
        shutil.copy2(out_glb, os.path.join(DEMO_MOBS_DIR, out_glb_name))

    zs = [v.co.z for v in mesh_obj.data.vertices]
    ys = [v.co.y for v in mesh_obj.data.vertices]
    xs = [v.co.x for v in mesh_obj.data.vertices]
    print(f"EXPORTED {out_glb_name}: size=({max(xs)-min(xs):.2f} x {max(ys)-min(ys):.2f} x {max(zs)-min(zs):.2f})m, min_z={min(zs):.3f}, actions={[n for n,_,_ in built]}")
    return arm, mesh_obj, {n: a for n, a, _ in built}


def render_comparison_preview():
    """Render a crisp 2x2 studio sheet comparing Base vs 1.5x Shaggy Elder Mammoth & Rhino!"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filter_size = 0.01

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.34, 0.44, 0.46, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.75

    # Ground plane
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=36.0)
    mg = bpy.data.meshes.new("Floor")
    bm.to_mesh(mg)
    bm.free()
    fl = bpy.data.objects.new("Floor", mg)
    scene.collection.objects.link(fl)
    fl.data.materials.append(make_matte_mat("FloorMat", (0.24, 0.30, 0.18), roughness=0.95))

    sun_d = bpy.data.lights.new("Sun", type='SUN')
    sun_d.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_d)
    sun.rotation_euler = Euler((math.radians(52), math.radians(14), math.radians(-38)), 'XYZ')
    scene.collection.objects.link(sun)

    fill_d = bpy.data.lights.new("Fill", type='AREA')
    fill_d.energy = 450.0
    fill_d.size = 6.0
    fill = bpy.data.objects.new("Fill", fill_d)
    fill.location = Vector((6.0, -7.0, 5.0))
    fill.rotation_euler = (Vector((0, 0, 2.0)) - fill.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(fill)

    lineup = [
        ("mob_rhino.glb",         (-6.2,  0.0, 0.0),  0.42),
        ("mob_elder_rhino.glb",   (-2.6,  0.0, 0.0),  0.34),
        ("mob_mammoth.glb",       ( 2.0,  0.0, 0.0), -0.30),
        ("mob_elder_mammoth.glb", ( 7.2,  0.0, 0.0), -0.40),
    ]
    for fname, loc, yaw in lineup:
        p = os.path.join(DEMO_MOBS_DIR, fname)
        if not os.path.exists(p):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        added = [o for o in bpy.data.objects if o not in before]
        for o in added:
            if o.parent is None:
                o.location = Vector(loc)
                o.rotation_euler = Euler((0.0, 0.0, yaw), 'XYZ')

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 36.0
    cam = bpy.data.objects.new("Cam", cam_d)
    cam.location = Vector((0.8, -16.8, 3.8))
    cam.rotation_euler = (Vector((0.8, 0.0, 2.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.filepath = PREVIEW_OUT
    bpy.ops.render.render(write_still=True)
    print("RENDERED PREVIEW ->", PREVIEW_OUT)


def main():
    # Build Elder Mammoth in a fresh load of primal_mobs.blend (never mutates primal_mobs.blend!)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.open_mainfile(filepath=IN_BLEND)
    bpy.context.scene.render.fps = 30
    mobs_col = bpy.data.collections.get("Mobs_Faceted_LowPoly") or bpy.context.scene.collection
    build_elder_giant("Mob_Mammoth", "Mob_Elder_Mammoth", "mob_elder_mammoth.glb", upgrade_elder_mammoth_geometry, mobs_col)

    # Build Elder Rhino in a fresh load of primal_mobs.blend
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.open_mainfile(filepath=IN_BLEND)
    bpy.context.scene.render.fps = 30
    mobs_col = bpy.data.collections.get("Mobs_Faceted_LowPoly") or bpy.context.scene.collection
    build_elder_giant("Mob_Rhino", "Mob_Elder_Rhino", "mob_elder_rhino.glb", upgrade_elder_rhino_geometry, mobs_col)

    render_comparison_preview()
    print("DONE! Elder Mammoth & Elder Rhino (1.5x Shaggy Giants) exported & previewed!")


if __name__ == "__main__":
    main()
