import bpy
import bmesh
import math
import os
import shutil
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — QUADRUPED AUTO-RIGGER & 5-ANIMATION GENERATOR FOR ALL 6 MOBS
# Input:  D:\UIT\NamBonUIT\primalps1\blender\primal_mobs.blend
# Output:
#   - D:\UIT\NamBonUIT\primalps1\blender\primal_mobs_animated.blend
#   - D:\UIT\NamBonUIT\primalps1\exports\mobs\mob_*.glb (6 rigged + animated GLBs)
#   - D:\UIT\NamBonUIT\primalps1\renders\preview_mobs_anims.png (6x3 contact sheet)
#
# Upgraded articulated quadruped rigs (12-14 bones, zero leg cross-bleeding):
#   Root, Spine_B, Neck, Head
#   Leg_FL_U -> Leg_FL_L, Leg_FR_U -> Leg_FR_L
#   Leg_BL_U -> Leg_BL_L, Leg_BR_U -> Leg_BR_L
#   + Mammoth: Trunk_1 -> Trunk_2
#   + Mountain Lion: Tail_1 -> Tail_2
#
# Animations (30 FPS, named NLA tracks for Godot glTF 2.0):
#   All 6 mobs: Idle (60f loop), Walk (32f loop), Run (18f loop), Attack (24f), Death (36f)
#   Goat:       + Graze (72f loop)
#   Rhino:      + Graze (72f loop), Charge (42f)
#   Mammoth:    + Graze (72f loop), Charge (45f)
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
IN_BLEND = os.path.join(BASE_DIR, "blender", "primal_mobs.blend")
OUT_BLEND = os.path.join(BASE_DIR, "blender", "primal_mobs_animated.blend")
EXPORT_DIR = os.path.join(BASE_DIR, "exports", "mobs")
DEMO_MOBS_DIR = os.path.join(BASE_DIR, "demo_godot", "assets", "mobs")
RENDER_DIR = os.path.join(BASE_DIR, "renders")
SHEET_OUT = os.path.join(RENDER_DIR, "preview_mobs_anims.png")
GRAZE_CHARGE_SHEET_OUT = os.path.join(RENDER_DIR, "preview_graze_charge.png")
POUNCE_BITE_SHEET_OUT = os.path.join(RENDER_DIR, "preview_pounce_bite.png")

os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def seg_dist(p, a, b):
    ab = b - a
    l2 = ab.length_squared
    if l2 < 1e-6:
        return (p - a).length
    t = clamp((p - a).dot(ab) / l2, 0.0, 1.0)
    return (p - (a + ab * t)).length


def w_euler(rx=0.0, ry=0.0, rz=0.0):
    """World-space rotation matrix (degrees, XYZ).
    Every mob faces -Y, UP = +Z, Left = +X, Right = -X:
      +rx: Head/Neck/Root pitch DOWN (toward -Z) | Legs swing BACKWARD (+Y) / knee bends back
      -rx: Head/Neck/Root pitch UP   (toward +Z) | Legs swing FORWARD  (-Y)
      +ry: Roll side-to-side (e.g. Death collapse onto side!)
      +rz: Turn LEFT (+X) | -rz: Turn RIGHT (-X)
    """
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix()


def compose(base, over):
    d = dict(base)
    d.update(over)
    return d


# ==============================================================================
# SPECIES RIG DEFINITIONS (EXTRACTED & UPGRADED WITH KNEE/ELBOW/TRUNK/TAIL JOINTS)
# ==============================================================================

def build_upgraded_rig_spec(mesh_name, old_arm):
    """Upgrade the existing 8-9 bone rig into a 12-14 bone articulated quadruped rig."""
    ob = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in old_arm.data.bones}

    root_h, root_t = ob["Root"]
    sb_h, sb_t = ob["Spine_B"]
    nk_h, nk_t = ob["Neck"]
    hd_h, hd_t = ob["Head"]

    bones = [
        ("Root",    root_h, root_t, None),
        ("Spine_B", sb_h,   sb_t,   "Root"),
        ("Neck",    nk_h,   nk_t,   "Root"),
        ("Head",    hd_h,   hd_t,   "Neck"),
    ]

    # Split each leg into Upper (hip/shoulder -> knee/elbow) + Lower (knee/elbow -> paw/hoof)
    for leg_tag, parent_name in [
        ("FL", "Root"), ("FR", "Root"),
        ("BL", "Spine_B"), ("BR", "Spine_B"),
    ]:
        h, t = ob[f"Leg_{leg_tag}"]
        # Mid joint placed slightly higher on hind legs (authentic hock/stifle silhouette)
        frac = 0.50 if leg_tag.startswith("F") else 0.52
        mid = h.lerp(t, frac)
        # Subtle organic bend offset so knees/elbows bend naturally
        if leg_tag.startswith("F"):
            mid.y += abs(h.z - t.z) * 0.04  # Elbow slightly back
        else:
            mid.y += abs(h.z - t.z) * 0.06  # Hock slightly back
        bones.append((f"Leg_{leg_tag}_U", h,   mid, parent_name))
        bones.append((f"Leg_{leg_tag}_L", mid, t,   f"Leg_{leg_tag}_U"))

    if mesh_name == "Mob_Mammoth":
        th, tt = ob["Trunk"]
        t_mid = th.lerp(tt, 0.48)
        t_mid.y -= 0.14
        bones.append(("Trunk_1", th,    t_mid, "Head"))
        bones.append(("Trunk_2", t_mid, tt,    "Trunk_1"))
    elif mesh_name == "Mob_Mountain_Lion":
        th, tt = ob["Tail"]
        t_mid = th.lerp(tt, 0.50)
        bones.append(("Tail_1", th,    t_mid, "Spine_B"))
        bones.append(("Tail_2", t_mid, tt,    "Tail_1"))

    # Add hinged lower Jaw bone for predators so they roar & open wide when pouncing!
    if mesh_name == "Mob_Grizzly_Bear":
        bones.append(("Jaw", Vector((0.0, -1.24, 1.01)), Vector((0.0, -1.66, 0.90)), "Head"))
    elif mesh_name == "Mob_Mountain_Lion":
        bones.append(("Jaw", Vector((0.0, -0.84, 0.71)), Vector((0.0, -1.07, 0.65)), "Head"))
    elif mesh_name == "Mob_Sabertooth":
        bones.append(("Jaw", Vector((0.0, -0.88, 0.77)), Vector((0.0, -1.14, 0.69)), "Head"))

    return bones


def _make_solid_mat(name, rgba):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.78
    return mat


def _append_predator_jaw_geometry(mesh_obj):
    """Append hinged lower jaw + crimson inner mouth + sharp ivory teeth for Bear/Lion/Sabertooth.
    Returns (jaw_vert_indices, head_vert_indices) so skinning binds lower jaw cleanly to Jaw bone!
    """
    mname = mesh_obj.name
    specs = {
        "Mob_Grizzly_Bear":  {"hinge": (0.0, -1.24, 1.01), "len": 0.40, "w": 0.145, "h": 0.112, "fang_h": 0.072, "jaw_mat_idx": 1},
        "Mob_Mountain_Lion": {"hinge": (0.0, -0.84, 0.71), "len": 0.22, "w": 0.108, "h": 0.078, "fang_h": 0.048, "jaw_mat_idx": 2},
        "Mob_Sabertooth":    {"hinge": (0.0, -0.88, 0.77), "len": 0.24, "w": 0.115, "h": 0.084, "fang_h": 0.052, "jaw_mat_idx": 3},
    }
    if mname not in specs:
        return set(), set()
    sp = specs[mname]
    hx, hy, hz = sp["hinge"]
    ln, hw, hh, fh = sp["len"], sp["w"], sp["h"], sp["fang_h"]

    mat_mouth = _make_solid_mat("mob_mouth_red", (0.28, 0.03, 0.03, 1.0))
    mat_teeth = _make_solid_mat("mob_tooth_ivory", (0.92, 0.88, 0.76, 1.0))
    idx_mouth = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_mouth)
    idx_teeth = len(mesh_obj.data.materials)
    mesh_obj.data.materials.append(mat_teeth)
    idx_jaw = min(sp["jaw_mat_idx"], idx_mouth - 1)

    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.ensure_lookup_table()
    old_count = len(bm.verts)

    def add_box_part(center, half_xyz, mat_i, rot_x_deg=0.0):
        ret = bmesh.ops.create_cube(bm, size=2.0)
        vs = ret["verts"]
        rm = Euler((math.radians(rot_x_deg), 0.0, 0.0), 'XYZ').to_matrix().to_4x4()
        c = Vector(center)
        for v in vs:
            p = Vector((v.co.x * half_xyz[0], v.co.y * half_xyz[1], v.co.z * half_xyz[2]))
            v.co = rm @ p + c
        vset = set(vs)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                f.material_index = mat_i
        return vs

    def add_fang(base_pt, tip_pt, rad, mat_i):
        v0, v1 = Vector(base_pt), Vector(tip_pt)
        ax = (v1 - v0).normalized()
        ref = Vector((1, 0, 0)) if abs(ax.x) < 0.9 else Vector((0, 1, 0))
        yd = ax.cross(ref).normalized()
        xd = yd.cross(ax).normalized()
        ring = [bm.verts.new(v0 + (xd * math.cos(2 * math.pi * k / 4) + yd * math.sin(2 * math.pi * k / 4)) * rad) for k in range(4)]
        tv = bm.verts.new(v1)
        for k in range(4):
            nk = (k + 1) % 4
            f = bm.faces.new((ring[k], ring[nk], tv))
            f.material_index = mat_i
        fb = bm.faces.new(list(reversed(ring)))
        fb.material_index = mat_i
        return ring + [tv]

    # 1. Fixed upper dark crimson palate tucked cleanly inside snout (weighted to Head)
    head_new = []
    head_new += add_box_part((hx, hy - ln * 0.44, hz + hh * 0.14), (hw * 0.86, ln * 0.46, hh * 0.28), idx_mouth)
    # Upper throat shadow wall so open roaring mouth looks deep & menacing!
    head_new += add_box_part((hx, hy - ln * 0.08, hz - hh * 0.05), (hw * 0.82, ln * 0.16, hh * 0.56), idx_mouth)
    # Extra upper sharp fangs for Bear & Mountain Lion (Sabertooth already has huge iconic saber tusks!)
    if mname != "Mob_Sabertooth":
        for side in (-1.0, 1.0):
            head_new += add_fang((hx + side * hw * 0.62, hy - ln * 0.72, hz + hh * 0.06),
                                 (hx + side * hw * 0.56, hy - ln * 0.76, hz - fh * 1.12), hw * 0.16, idx_teeth)

    # 2. Hinged lower jaw + tongue/inner red mouth + gleaming lower teeth/fangs (weighted to Jaw!)
    jaw_new = []
    # Solid lower jawbone shell
    jaw_new += add_box_part((hx, hy - ln * 0.50, hz - hh * 0.58), (hw * 0.90, ln * 0.52, hh * 0.46), idx_jaw, rot_x_deg=4.0)
    # Crimson inner tongue & floor of lower jaw
    jaw_new += add_box_part((hx, hy - ln * 0.46, hz - hh * 0.18), (hw * 0.74, ln * 0.44, hh * 0.24), idx_mouth, rot_x_deg=4.0)
    # Lower front canines + row of small sharp teeth!
    for side in (-1.0, 1.0):
        jaw_new += add_fang((hx + side * hw * 0.58, hy - ln * 0.86, hz - hh * 0.12),
                            (hx + side * hw * 0.54, hy - ln * 0.90, hz + fh * 0.98), hw * 0.15, idx_teeth)
    for tx_f in (-0.30, 0.0, 0.30):
        jaw_new += add_fang((hx + tx_f * hw, hy - ln * 0.90, hz - hh * 0.14),
                            (hx + tx_f * hw, hy - ln * 0.93, hz + fh * 0.48), hw * 0.10, idx_teeth)

    # Collect final indices cleanly before converting back to mesh
    bm.verts.ensure_lookup_table()
    head_idx_set = set()
    jaw_idx_set = set()
    head_vset = set(head_new)
    jaw_vset = set(jaw_new)
    for vi, v in enumerate(bm.verts):
        v.index = vi
        if v in jaw_vset:
            jaw_idx_set.add(vi)
        elif v in head_vset:
            head_idx_set.add(vi)

    bm.to_mesh(mesh_obj.data)
    bm.free()
    for p in mesh_obj.data.polygons:
        p.use_smooth = False
    print(f"  Added hinged Jaw to {mname}: +{len(jaw_idx_set)} jaw verts, +{len(head_idx_set)} palate verts (total={old_count + len(jaw_idx_set) + len(head_idx_set)})")
    return jaw_idx_set, head_idx_set


def rebuild_and_skin_mob(mesh_obj, old_arm, col):
    """Detach mesh cleanly at origin, delete old rig, build upgraded articulated rig, & skin."""
    mesh_name = mesh_obj.name
    bones_spec = build_upgraded_rig_spec(mesh_name, old_arm)

    # Detach mesh cleanly at world origin (0,0,0) with identity transform
    mesh_obj.parent = None
    mesh_obj.matrix_parent_inverse.identity()
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.rotation_euler = (0.0, 0.0, 0.0)
    mesh_obj.scale = (1.0, 1.0, 1.0)
    for m in list(mesh_obj.modifiers):
        if m.type == 'ARMATURE':
            mesh_obj.modifiers.remove(m)
    mesh_obj.vertex_groups.clear()

    # Append hinged lower jaw + crimson inner mouth + sharp teeth to predators BEFORE skinning!
    jaw_vert_ids, palate_vert_ids = _append_predator_jaw_geometry(mesh_obj)

    # Remove old armature
    old_data = old_arm.data
    bpy.data.objects.remove(old_arm, do_unlink=True)
    bpy.data.armatures.remove(old_data, do_unlink=True)

    # Build new armature
    arm_data = bpy.data.armatures.new(mesh_name + "_Arm")
    arm_obj = bpy.data.objects.new(mesh_name + "_Rig", arm_data)
    col.objects.link(arm_obj)

    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')

    eb = arm_data.edit_bones
    created = {}
    for bname, head, tail, parent_name in bones_spec:
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_name and parent_name in created:
            b.parent = created[parent_name]
        created[bname] = b
    bpy.ops.object.mode_set(mode='OBJECT')

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj

    # Compute anatomical thresholds for strict non-bleeding skinning
    v_zs = [v.co.z for v in mesh_obj.data.vertices]
    max_z = max(v_zs)
    leg_z_cut = bones_spec[4][1].z * 0.96  # Cleanly include upper thigh/haunch in leg weights!
    head_y_cut = bones_spec[3][1].y + 0.08  # Forward of Neck->Head joint = Head/eyes/horns!
    mid_y = (bones_spec[0][1].y + bones_spec[1][1].y) * 0.5

    segs = [(bn, Vector(h), Vector(t)) for bn, h, t, _ in bones_spec]
    vgs = {bn: mesh_obj.vertex_groups.new(name=bn) for bn, _, _ in segs}

    # Check if species has trunk/tail
    has_trunk = any(bn == "Trunk_1" for bn, _, _ in segs)
    has_tail = any(bn == "Tail_1" for bn, _, _ in segs)

    for v in mesh_obj.data.vertices:
        p = v.co

        # 0. Predator hinged lower jaw & palate (100% locked to Jaw / Head bones!)
        if v.index in jaw_vert_ids and "Jaw" in vgs:
            vgs["Jaw"].add([v.index], 1.0, 'REPLACE')
            continue
        if v.index in palate_vert_ids:
            vgs["Head"].add([v.index], 1.0, 'REPLACE')
            continue

        # 1. Mammoth trunk vertices (low front extension below skull!)
        if has_trunk and p.y < bones_spec[3][1].y - 0.15 and p.z < bones_spec[3][1].z - 0.25 and abs(p.x) < 0.42:
            d1 = seg_dist(p, *[(h, t) for bn, h, t in segs if bn == "Trunk_1"][0])
            d2 = seg_dist(p, *[(h, t) for bn, h, t in segs if bn == "Trunk_2"][0])
            if d1 < 0.55 or d2 < 0.55:
                w1 = 1.0 / max(d1, 0.03)
                w2 = 1.0 / max(d2, 0.03)
                s = w1 + w2
                vgs["Trunk_1"].add([v.index], w1 / s, 'REPLACE')
                vgs["Trunk_2"].add([v.index], w2 / s, 'REPLACE')
                continue

        # 2. Mountain Lion long tail vertices (behind rump!)
        if has_tail and p.y > bones_spec[1][2].y + 0.02 and abs(p.x) < 0.24:
            d1 = seg_dist(p, *[(h, t) for bn, h, t in segs if bn == "Tail_1"][0])
            d2 = seg_dist(p, *[(h, t) for bn, h, t in segs if bn == "Tail_2"][0])
            w1 = 1.0 / max(d1, 0.03)
            w2 = 1.0 / max(d2, 0.03)
            s = w1 + w2
            vgs["Tail_1"].add([v.index], w1 / s, 'REPLACE')
            vgs["Tail_2"].add([v.index], w2 / s, 'REPLACE')
            continue

        # 3. Head, fierce slanted eyes, ears, horns, tusks & full-length saber fangs stay 100% rigid on Head!
        if (p.y < head_y_cut and p.z > leg_z_cut * 0.55) or (mesh_name in ("Mob_Sabertooth", "Mob_Mountain_Lion") and p.y < head_y_cut - 0.02):
            vgs["Head"].add([v.index], 1.0, 'REPLACE')
            continue

        # 4. Legs isolated strictly by X sign (left/right) and front/back Y so limbs never bleed!
        if p.z < leg_z_cut:
            side = "L" if p.x >= 0.0 else "R"
            fb = "F" if p.y < mid_y else "B"
            u_name = f"Leg_{fb}{side}_U"
            l_name = f"Leg_{fb}{side}_L"
            u_seg = [(h, t) for bn, h, t in segs if bn == u_name][0]
            l_seg = [(h, t) for bn, h, t in segs if bn == l_name][0]
            du = seg_dist(p, *u_seg)
            dl = seg_dist(p, *l_seg)
            # Blend smoothly only near the knee/elbow joint
            joint_z = u_seg[1].z
            if abs(p.z - joint_z) < max_z * 0.08:
                wu = 1.0 / max(du, 0.03)
                wl = 1.0 / max(dl, 0.03)
                s = wu + wl
                vgs[u_name].add([v.index], wu / s, 'REPLACE')
                vgs[l_name].add([v.index], wl / s, 'REPLACE')
            elif p.z >= joint_z:
                vgs[u_name].add([v.index], 1.0, 'REPLACE')
            else:
                vgs[l_name].add([v.index], 1.0, 'REPLACE')
            continue

        # 5. Upper torso/neck core -> smooth blend across nearest 2 core bones
        core = [(bn, h, t) for bn, h, t in segs if bn in ("Root", "Spine_B", "Neck", "Head")]
        dists = sorted(((seg_dist(p, h, t), bn) for bn, h, t in core), key=lambda x: x[0])
        d0, b0 = dists[0]
        if len(dists) > 1 and dists[1][0] < d0 * 1.55:
            d1, b1 = dists[1]
            w0 = 1.0 / max(d0, 0.04)
            w1 = 1.0 / max(d1, 0.04)
            s = w0 + w1
            vgs[b0].add([v.index], w0 / s, 'REPLACE')
            vgs[b1].add([v.index], w1 / s, 'REPLACE')
        else:
            vgs[b0].add([v.index], 1.0, 'REPLACE')

    bone_order = [bn for bn, _, _, _ in bones_spec]
    return arm_obj, bone_order


# ==============================================================================
# WORLD-SPACE POSE EVALUATOR (ZERO LOCAL-AXIS GUESSING!)
# ==============================================================================

def apply_mob_pose(arm, bone_order, pose_dict, frame, keyframe=True):
    arm_mw3 = arm.matrix_world.to_3x3().normalized()
    arm_inv3 = arm_mw3.inverted()
    posed_arm_rot = {}

    for bname in bone_order:
        pb = arm.pose.bones[bname]
        pb.rotation_mode = 'QUATERNION'
        b_rest_arm = pb.bone.matrix_local.to_3x3().normalized()
        b_rest_world = arm_mw3 @ b_rest_arm

        rx, ry, rz = pose_dict.get(bname, (0.0, 0.0, 0.0))
        if bname == "Jaw":
            # Keep Jaw smoothly hinged directly under Head! Positive jaw_open drops lower jaw DOWN (-Z)!
            hrx, hry, hrz = pose_dict.get("Head", (0.0, 0.0, 0.0))
            j_open = float(pose_dict.get("jaw_open", 0.0))
            rx, ry, rz = hrx + j_open, hry, hrz
        r_target_world = w_euler(rx, ry, rz) @ b_rest_world
        r_target_arm = arm_inv3 @ r_target_world

        if pb.parent and pb.parent.name in posed_arm_rot:
            p_rest_arm = pb.parent.bone.matrix_local.to_3x3().normalized()
            r_rest_rel = p_rest_arm.inverted() @ b_rest_arm
            p_posed_arm = posed_arm_rot[pb.parent.name]
            r_basis = r_rest_rel.inverted() @ p_posed_arm.inverted() @ r_target_arm
        else:
            r_basis = b_rest_arm.inverted() @ r_target_arm

        posed_arm_rot[bname] = r_target_arm
        pb.rotation_quaternion = r_basis.to_quaternion().normalized()
        if bname == "Root":
            dx, dy, dz = pose_dict.get("root_loc", (0.0, 0.0, 0.0))
            pb.location = b_rest_arm.inverted() @ (arm_inv3 @ Vector((dx, dy, dz)))
            if keyframe:
                pb.keyframe_insert("location", frame=frame)
        if keyframe:
            pb.keyframe_insert("rotation_quaternion", frame=frame)


def get_action_fcurves(act):
    if hasattr(act, "layers") and len(act.layers) > 0:
        for layer in act.layers:
            for strip in layer.strips:
                for slot in act.slots:
                    cb = strip.channelbag(slot)
                    if cb is not None:
                        return list(cb.fcurves)
    if hasattr(act, "fcurves"):
        return list(act.fcurves)
    return []


def build_action(arm, bone_order, name, keyframes, end_frame=None, blend_name=None):
    act = bpy.data.actions.new(name=blend_name or name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act

    for frame, pose in keyframes:
        apply_mob_pose(arm, bone_order, pose, frame, keyframe=True)

    for fc in get_action_fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = 'BEZIER'
            kp.handle_left_type = 'AUTO_CLAMPED'
            kp.handle_right_type = 'AUTO_CLAMPED'
        fc.update()

    f_min = keyframes[0][0]
    f_max = end_frame if end_frame is not None else keyframes[-1][0]
    return name, act, (f_min, f_max)


def get_mesh_world_min_z(mesh_obj):
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    eval_obj = mesh_obj.evaluated_get(deps)
    eval_mesh = eval_obj.to_mesh()
    mw = eval_obj.matrix_world
    min_z = min((mw @ v.co).z for v in eval_mesh.vertices)
    eval_obj.to_mesh_clear()
    return min_z


def calibrate_ground_frame(arm, mesh_obj, act, check_frame, from_frame):
    """Adjust Root location Z on keyframes >= from_frame so lowest vertex sits flush at Z = 0.0."""
    arm.animation_data.action = act
    bpy.context.scene.frame_set(check_frame)
    min_z = get_mesh_world_min_z(mesh_obj)
    if abs(min_z) > 0.015:
        root_pb = arm.pose.bones["Root"]
        arm_mw3 = arm.matrix_world.to_3x3().normalized()
        b_rest_world = arm_mw3 @ root_pb.bone.matrix_local.to_3x3().normalized()
        local_delta = b_rest_world.inverted() @ Vector((0.0, 0.0, -min_z))
        for fc in get_action_fcurves(act):
            if fc.data_path == 'pose.bones["Root"].location':
                cd = local_delta[fc.array_index]
                for kp in fc.keyframe_points:
                    if kp.co.x >= from_frame:
                        kp.co.y += cd
                fc.update()


# ==============================================================================
# SPECIES PERSONALITY PARAMETERS & 5 QUADRUPED ANIMATIONS
# ==============================================================================

SPECIES_CFG = {
    "Mob_Grizzly_Bear":  {"bob": 0.048, "walk_ang": 24, "run_ang": 40, "atk": "bear_swipe",   "scale_h": 1.88},
    "Mob_Mountain_Goat": {"bob": 0.030, "walk_ang": 26, "run_ang": 44, "atk": "horn_butt",    "scale_h": 1.27},
    "Mob_Mountain_Lion": {"bob": 0.030, "walk_ang": 28, "run_ang": 48, "atk": "cat_pounce",   "scale_h": 1.04},
    "Mob_Sabertooth":    {"bob": 0.032, "walk_ang": 26, "run_ang": 46, "atk": "cat_pounce",   "scale_h": 1.21},
    "Mob_Rhino":         {"bob": 0.035, "walk_ang": 20, "run_ang": 34, "atk": "rhino_gore",   "scale_h": 1.97},
    "Mob_Mammoth":       {"bob": 0.055, "walk_ang": 18, "run_ang": 28, "atk": "mammoth_slam", "scale_h": 3.19},
}


def make_mob_animations(arm, mesh_obj, bone_order):
    cfg = SPECIES_CFG[mesh_obj.name]
    bob = cfg["bob"]
    wa = cfg["walk_ang"]
    ra = cfg["run_ang"]
    atk_style = cfg["atk"]
    h_scl = cfg["scale_h"]
    has_trunk = "Trunk_1" in bone_order
    has_tail = "Tail_1" in bone_order

    def bonus(p, tr1=0, tr2=0, tl1=(0,0,0), tl2=(0,0,0)):
        out = dict(p)
        if has_trunk:
            out["Trunk_1"] = tr1 if isinstance(tr1, tuple) else (tr1, 0, 0)
            out["Trunk_2"] = tr2 if isinstance(tr2, tuple) else (tr2, 0, 0)
        if has_tail:
            out["Tail_1"] = tl1
            out["Tail_2"] = tl2
        return out

    base = {"root_loc": (0.0, 0.0, 0.0)}

    # 1. Idle (60f loop): Breathing + alert head scan + trunk/tail motion
    idle_1 = bonus(base, tr1=6, tr2=10, tl1=(4, 0, 14), tl2=(8, 0, 26))
    idle_2 = bonus({
        "root_loc": (0.0, 0.0, bob * 0.45),
        "Root": (-2, 0, 0), "Spine_B": (1, 0, 0),
        "Neck": (-5, 0, 8), "Head": (-4, 0, 12),
    }, tr1=-10, tr2=-18, tl1=(8, 0, -16), tl2=(12, 0, -28))
    idle_3 = bonus({
        "root_loc": (0.0, 0.0, -bob * 0.30),
        "Root": (2, 0, 0), "Spine_B": (-1, 0, 0),
        "Neck": (4, 0, -8), "Head": (3, 0, -10),
    }, tr1=10, tr2=20, tl1=(2, 0, 12), tl2=(6, 0, 22))
    act_idle = build_action(arm, bone_order, "Idle", [
        (1, idle_1), (16, idle_2), (31, idle_1), (46, idle_3), (60, idle_1),
    ], blend_name=f"{mesh_obj.name}_Idle")

    # 2. Walk (32f loop): Diagonal quadruped gait (FL+BR together, FR+BL together!)
    w_a = bonus({
        "root_loc": (0.0, 0.0, -bob * 0.4),
        "Root": (2, 0, -3), "Spine_B": (-1, 0, 3), "Neck": (3, 0, 2), "Head": (2, 0, 3),
        # FL & BR forward (-rx upper, slight bend lower); FR & BL push back (+rx upper)
        "Leg_FL_U": (-wa, 0, 0), "Leg_FL_L": (-wa * 0.5, 0, 0),
        "Leg_BR_U": (-wa, 0, 0), "Leg_BR_L": (-wa * 0.4, 0, 0),
        "Leg_FR_U": ( wa, 0, 0), "Leg_FR_L": ( wa * 1.1, 0, 0),
        "Leg_BL_U": ( wa, 0, 0), "Leg_BL_L": ( wa * 1.0, 0, 0),
    }, tr1=-6, tr2=-12, tl1=(6, 0, 18), tl2=(12, 0, 30))

    w_mid_a = bonus({
        "root_loc": (0.0, 0.0, bob * 0.5),
        "Root": (-1, 0, 0), "Spine_B": (1, 0, 0), "Neck": (-2, 0, 0), "Head": (-2, 0, 0),
        "Leg_FL_U": (0, 0, 0), "Leg_FL_L": (0, 0, 0),
        "Leg_BR_U": (0, 0, 0), "Leg_BR_L": (0, 0, 0),
        # Passing legs fold backward cleanly so paws clear ground!
        "Leg_FR_U": (-wa * 0.4, 0, 0), "Leg_FR_L": (wa * 0.9, 0, 0),
        "Leg_BL_U": (-wa * 0.4, 0, 0), "Leg_BL_L": (wa * 0.9, 0, 0),
    }, tr1=4, tr2=8, tl1=(4, 0, 0), tl2=(8, 0, 0))

    w_b = bonus({
        "root_loc": (0.0, 0.0, -bob * 0.4),
        "Root": (2, 0, 3), "Spine_B": (-1, 0, -3), "Neck": (3, 0, -2), "Head": (2, 0, -3),
        "Leg_FR_U": (-wa, 0, 0), "Leg_FR_L": (-wa * 0.5, 0, 0),
        "Leg_BL_U": (-wa, 0, 0), "Leg_BL_L": (-wa * 0.4, 0, 0),
        "Leg_FL_U": ( wa, 0, 0), "Leg_FL_L": ( wa * 1.1, 0, 0),
        "Leg_BR_U": ( wa, 0, 0), "Leg_BR_L": ( wa * 1.0, 0, 0),
    }, tr1=10, tr2=18, tl1=(6, 0, -18), tl2=(12, 0, -30))

    w_mid_b = bonus({
        "root_loc": (0.0, 0.0, bob * 0.5),
        "Root": (-1, 0, 0), "Spine_B": (1, 0, 0), "Neck": (-2, 0, 0), "Head": (-2, 0, 0),
        "Leg_FR_U": (0, 0, 0), "Leg_FR_L": (0, 0, 0),
        "Leg_BL_U": (0, 0, 0), "Leg_BL_L": (0, 0, 0),
        "Leg_FL_U": (-wa * 0.4, 0, 0), "Leg_FL_L": (wa * 0.9, 0, 0),
        "Leg_BR_U": (-wa * 0.4, 0, 0), "Leg_BR_L": (wa * 0.9, 0, 0),
    }, tr1=0, tr2=-4, tl1=(4, 0, 0), tl2=(8, 0, 0))

    act_walk = build_action(arm, bone_order, "Walk", [
        (1, w_a), (9, w_mid_a), (17, w_b), (25, w_mid_b), (33, w_a),
    ], end_frame=32, blend_name=f"{mesh_obj.name}_Walk")

    # 3. Run (18f loop): Powerful quadruped gallop/bound!
    r_ext = bonus({
        "root_loc": (0.0, 0.0, bob * 1.8),
        "Root": (-8, 0, 0), "Spine_B": (8, 0, 0), "Neck": (-10, 0, 0), "Head": (-6, 0, 0),
        "Leg_FL_U": (-ra, 0, 0), "Leg_FL_L": (-ra * 0.4, 0, 0),
        "Leg_FR_U": (-ra * 0.9, 0, 0), "Leg_FR_L": (-ra * 0.3, 0, 0),
        "Leg_BL_U": ( ra, 0, 0), "Leg_BL_L": ( ra * 0.8, 0, 0),
        "Leg_BR_U": ( ra * 0.9, 0, 0), "Leg_BR_L": ( ra * 0.7, 0, 0),
    }, tr1=-18, tr2=-28, tl1=(-14, 0, 6), tl2=(-24, 0, 12))

    r_gather = bonus({
        "root_loc": (0.0, 0.0, -bob * 0.9),
        "Root": (8, 0, 0), "Spine_B": (-8, 0, 0), "Neck": (8, 0, 0), "Head": (4, 0, 0),
        "Leg_FL_U": ( ra * 0.8, 0, 0), "Leg_FL_L": ( ra * 1.1, 0, 0),
        "Leg_FR_U": ( ra * 0.7, 0, 0), "Leg_FR_L": ( ra * 1.0, 0, 0),
        "Leg_BL_U": (-ra * 0.8, 0, 0), "Leg_BL_L": ( ra * 0.3, 0, 0),
        "Leg_BR_U": (-ra * 0.7, 0, 0), "Leg_BR_L": ( ra * 0.2, 0, 0),
    }, tr1=12, tr2=24, tl1=(12, 0, -6), tl2=(22, 0, -12))

    act_run = build_action(arm, bone_order, "Run", [
        (1, r_ext), (10, r_gather), (19, r_ext),
    ], end_frame=18, blend_name=f"{mesh_obj.name}_Run")

    # 4. Attack: Species-specific signature move!
    #    - Bear, Mountain Lion & Sabertooth: ferocious 40f POUNCE & BITE (vồ cắn!)
    #      Crouch coil -> Airborne leap -> Paw slam + downward bite -> Left/Right tear shake -> Rip up -> Recover!
    if atk_style == "bear_swipe":
        # Heavy prehistoric cave bear pounce-and-bite (40f) — grounded crouch & slam!
        pb_crouch = {
            "root_loc": (0.0, 0.28, 0.22),
            "Root": (10, 0, 0), "Spine_B": (-6, 0, 0), "Neck": (10, 0, 0), "Head": (-14, 0, 0),
            "jaw_open": 24.0,
            "Leg_FL_U": (18, 0, 8), "Leg_FL_L": (26, 0, 4),
            "Leg_FR_U": (18, 0, -8), "Leg_FR_L": (26, 0, -4),
            "Leg_BL_U": (-20, 0, 0), "Leg_BL_L": (30, 0, 0),
            "Leg_BR_U": (-20, 0, 0), "Leg_BR_L": (30, 0, 0),
        }
        pb_leap = {
            "root_loc": (0.0, -0.68, h_scl * 0.20),
            "Root": (-16, 0, 0), "Spine_B": (12, 0, 0), "Neck": (-10, 0, 0), "Head": (12, 0, 0),
            "jaw_open": 38.0,
            "Leg_FL_U": (-62, 0, 14), "Leg_FL_L": (-18, 0, 6),
            "Leg_FR_U": (-62, 0, -14), "Leg_FR_L": (-18, 0, -6),
            "Leg_BL_U": ( 42, 0, 0), "Leg_BL_L": ( 24, 0, 0),
            "Leg_BR_U": ( 42, 0, 0), "Leg_BR_L": ( 24, 0, 0),
        }
        pb_slam = {
            "root_loc": (0.0, -0.92, 0.08),
            "Root": (16, 0, 0), "Spine_B": (2, 0, 0), "Neck": (32, 0, 0), "Head": (38, 0, 0),
            "jaw_open": 34.0,
            "Leg_FL_U": (-26, 0, 10), "Leg_FL_L": (-6, 0, 0),
            "Leg_FR_U": (-26, 0, -10), "Leg_FR_L": (-6, 0, 0),
            "Leg_BL_U": ( 24, 0, 0), "Leg_BL_L": ( 12, 0, 0),
            "Leg_BR_U": ( 24, 0, 0), "Leg_BR_L": ( 12, 0, 0),
        }
        pb_shake_l = {
            "root_loc": (0.0, -0.90, 0.10),
            "Root": (14, 4, -7), "Spine_B": (2, 0, 5), "Neck": (26, 8, 18), "Head": (30, 10, 26),
            "jaw_open": 16.0,
            "Leg_FL_U": (-24, 0, 10), "Leg_FR_U": (-24, 0, -10),
            "Leg_BL_U": ( 22, 0, 0), "Leg_BR_U": ( 22, 0, 0),
        }
        pb_shake_r = {
            "root_loc": (0.0, -0.88, 0.10),
            "Root": (14, -4, 7), "Spine_B": (2, 0, -5), "Neck": (28, -8, -18), "Head": (32, -10, -26),
            "jaw_open": 16.0,
            "Leg_FL_U": (-24, 0, 10), "Leg_FR_U": (-24, 0, -10),
            "Leg_BL_U": ( 22, 0, 0), "Leg_BR_U": ( 22, 0, 0),
        }
        pb_yank = {
            "root_loc": (0.0, -0.70, 0.08),
            "Root": (-10, 0, 0), "Spine_B": (-4, 0, 0), "Neck": (-16, 0, 4), "Head": (-22, 0, 6),
            "jaw_open": 22.0,
            "Leg_FL_U": (-14, 0, 6), "Leg_FR_U": (-14, 0, -6),
            "Leg_BL_U": ( 14, 0, 0), "Leg_BR_U": ( 14, 0, 0),
        }
        act_atk = build_action(arm, bone_order, "Attack", [
            (1, base), (9, pb_crouch), (15, pb_leap), (21, pb_slam),
            (25, pb_shake_l), (29, pb_shake_r), (33, pb_yank), (40, base),
        ], blend_name=f"{mesh_obj.name}_Attack")

    elif atk_style == "cat_pounce":
        is_saber = (mesh_obj.name == "Mob_Sabertooth")
        # Sabertooth drives fangs deeper straight downward; Mountain Lion leaps slightly higher & farther!
        leap_h = h_scl * (0.28 if is_saber else 0.36)
        leap_y = -0.78 if is_saber else -0.88
        slam_y = -0.96 if is_saber else -1.04
        bite_n = 36 if is_saber else 30
        bite_h = 44 if is_saber else 36

        pb_crouch = bonus({
            "root_loc": (0.0, 0.24, 0.10),
            "Root": (10, 0, 0), "Spine_B": (-8, 0, 0), "Neck": (8, 0, 0), "Head": (-12, 0, 0),
            "jaw_open": 24.0,
            "Leg_FL_U": (24, 0, 6), "Leg_FL_L": (34, 0, 0),
            "Leg_FR_U": (24, 0, -6), "Leg_FR_L": (34, 0, 0),
            "Leg_BL_U": (-28, 0, 0), "Leg_BL_L": (42, 0, 0),
            "Leg_BR_U": (-28, 0, 0), "Leg_BR_L": (42, 0, 0),
        }, tl1=(-14, 0, 26), tl2=(-18, 0, 46))
        pb_leap = bonus({
            "root_loc": (0.0, leap_y, leap_h),
            "Root": (-18, 0, 0), "Spine_B": (14, 0, 0), "Neck": (-10, 0, 0), "Head": (16, 0, 0),
            "jaw_open": 38.0,
            "Leg_FL_U": (-60, 0, 12), "Leg_FL_L": (-16, 0, 4),
            "Leg_FR_U": (-60, 0, -12), "Leg_FR_L": (-16, 0, -4),
            "Leg_BL_U": ( 46, 0, 0), "Leg_BL_L": ( 28, 0, 0),
            "Leg_BR_U": ( 46, 0, 0), "Leg_BR_L": ( 28, 0, 0),
        }, tl1=(-26, 0, 0), tl2=(-34, 0, 0))
        pb_slam = bonus({
            "root_loc": (0.0, slam_y, 0.12),
            "Root": (18, 0, 0), "Spine_B": (4, 0, 0), "Neck": (bite_n, 0, 0), "Head": (bite_h, 0, 0),
            "jaw_open": 32.0,
            "Leg_FL_U": (-24, 0, 8), "Leg_FL_L": (-4, 0, 0),
            "Leg_FR_U": (-24, 0, -8), "Leg_FR_L": (-4, 0, 0),
            "Leg_BL_U": ( 26, 0, 0), "Leg_BL_L": ( 14, 0, 0),
            "Leg_BR_U": ( 26, 0, 0), "Leg_BR_L": ( 14, 0, 0),
        }, tl1=(6, 0, 14), tl2=(12, 0, 24))
        pb_shake_l = bonus({
            "root_loc": (0.0, slam_y + 0.03, 0.12),
            "Root": (15, 5, -7), "Spine_B": (2, 0, 6), "Neck": (bite_n - 8, 8, 20), "Head": (bite_h - 10, 12, 28),
            "jaw_open": 14.0,
            "Leg_FL_U": (-22, 0, 8), "Leg_FR_U": (-22, 0, -8),
            "Leg_BL_U": ( 24, 0, 0), "Leg_BR_U": ( 24, 0, 0),
        }, tl1=(4, 0, -28), tl2=(8, 0, -46))
        pb_shake_r = bonus({
            "root_loc": (0.0, slam_y + 0.05, 0.12),
            "Root": (15, -5, 7), "Spine_B": (2, 0, -6), "Neck": (bite_n - 6, -8, -20), "Head": (bite_h - 8, -12, -28),
            "jaw_open": 14.0,
            "Leg_FL_U": (-22, 0, 8), "Leg_FR_U": (-22, 0, -8),
            "Leg_BL_U": ( 24, 0, 0), "Leg_BR_U": ( 24, 0, 0),
        }, tl1=(4, 0, 28), tl2=(8, 0, 46))
        pb_yank = bonus({
            "root_loc": (0.0, slam_y + 0.24, 0.05),
            "Root": (-10, 0, 0), "Spine_B": (-4, 0, 0), "Neck": (-16, 0, 4), "Head": (-22, 0, 6),
            "jaw_open": 22.0,
            "Leg_FL_U": (-12, 0, 4), "Leg_FR_U": (-12, 0, -4),
            "Leg_BL_U": ( 14, 0, 0), "Leg_BR_U": ( 14, 0, 0),
        }, tl1=(-14, 0, -10), tl2=(-22, 0, -18))
        act_atk = build_action(arm, bone_order, "Attack", [
            (1, base), (9, pb_crouch), (15, pb_leap), (21, pb_slam),
            (25, pb_shake_l), (29, pb_shake_r), (33, pb_yank), (40, base),
        ], blend_name=f"{mesh_obj.name}_Attack")

    else:
        if atk_style == "horn_butt":
            # Authentic goat ram: rear head up (-16) then slam horns forward-down (+32)!
            a_wind = bonus({
                "root_loc": (0.0, 0.16, bob * 0.5),
                "Root": (-10, 0, 0), "Spine_B": (-4, 0, 0), "Neck": (-16, 0, 0), "Head": (-18, 0, 0),
                "Leg_FL_U": (-18, 0, 0), "Leg_FR_U": (-18, 0, 0),
                "Leg_BL_U": (12, 0, 0), "Leg_BR_U": (12, 0, 0),
            })
            a_hit = bonus({
                "root_loc": (0.0, -0.26, 0.0),
                "Root": (12, 0, 0), "Spine_B": (4, 0, 0), "Neck": (26, 0, 0), "Head": (34, 0, 0),
                "Leg_FL_U": (-28, 0, 0), "Leg_FR_U": (-28, 0, 0),
                "Leg_BL_U": ( 26, 0, 0), "Leg_BR_U": ( 26, 0, 0),
            })
        elif atk_style == "rhino_gore":
            a_wind = bonus({
                "root_loc": (0.0, 0.20, -bob * 1.4),
                "Root": (16, 0, 0), "Spine_B": (-4, 0, 0), "Neck": (26, 0, 0), "Head": (32, 0, 0),
                "Leg_FL_U": (16, 0, 0), "Leg_FR_U": (16, 0, 0),
                "Leg_BL_U": (-10, 0, 0), "Leg_BR_U": (-10, 0, 0),
            })
            a_hit = bonus({
                "root_loc": (0.0, -0.28, bob * 0.8),
                "Root": (-14, 0, 0), "Spine_B": (8, 0, 0), "Neck": (-28, 0, 0), "Head": (-36, 0, 0),
                "Leg_FL_U": (-30, 0, 0), "Leg_FR_U": (-30, 0, 0),
                "Leg_BL_U": ( 24, 0, 0), "Leg_BR_U": ( 24, 0, 0),
            })
        else:  # mammoth_slam
            a_wind = bonus({
                "root_loc": (0.0, 0.22, h_scl * 0.05),
                "Root": (-16, 0, 0), "Spine_B": (-8, 0, 0), "Neck": (-18, 0, 0), "Head": (-22, 0, 0),
                "Leg_FL_U": (-28, 0, 0), "Leg_FL_L": (-14, 0, 0),
                "Leg_FR_U": (-28, 0, 0), "Leg_FR_L": (-14, 0, 0),
            }, tr1=-54, tr2=-96)
            a_hit = bonus({
                "root_loc": (0.0, -0.26, h_scl * 0.09),
                "Root": (12, 0, 0), "Spine_B": (6, 0, 0), "Neck": (16, 0, 0), "Head": (20, 0, 0),
                "Leg_FL_U": ( 14, 0, 0), "Leg_FR_U": ( 14, 0, 0),
                "Leg_BL_U": ( 10, 0, 0), "Leg_BR_U": ( 10, 0, 0),
            }, tr1=22, tr2=36)

        act_atk = build_action(arm, bone_order, "Attack", [
            (1, base), (9, a_wind), (13, a_hit), (16, a_hit), (24, base),
        ], blend_name=f"{mesh_obj.name}_Attack")

    # 5. Death (36f one-shot): Recoil -> Legs buckle -> Collapse onto side flush at Z = 0!
    d_recoil = bonus({
        "root_loc": (0.0, 0.14, -h_scl * 0.04),
        "Root": (-10, 8, -8), "Spine_B": (-6, 6, 0), "Neck": (-14, 0, 10), "Head": (-18, 0, 14),
        "Leg_FL_U": (10, 0, 0), "Leg_FR_U": (-12, 0, 0),
        "Leg_BL_U": (-8, 0, 0), "Leg_BR_U": (10, 0, 0),
    }, tr1=-24, tr2=-42, tl1=(-14, 0, -18), tl2=(-22, 0, -32))

    d_buckle = bonus({
        "root_loc": (0.0, 0.10, -h_scl * 0.22),
        "Root": (4, 38, -4), "Spine_B": (4, 34, 0), "Neck": (10, 32, 8), "Head": (12, 30, 12),
        "Leg_FL_U": (-24, 32, 0), "Leg_FL_L": (42, 32, 0),
        "Leg_FR_U": ( 18, 36, 0), "Leg_FR_L": (34, 36, 0),
        "Leg_BL_U": (-22, 32, 0), "Leg_BL_L": (42, 32, 0),
        "Leg_BR_U": ( 18, 36, 0), "Leg_BR_L": (34, 36, 0),
    }, tr1=18, tr2=32, tl1=(12, 30, 10), tl2=(22, 30, 18))

    d_flat = bonus({
        "root_loc": (0.0, 0.10, -h_scl * 0.34),
        "Root": (0, 86, 0), "Spine_B": (0, 86, 0), "Neck": (6, 84, 10), "Head": (10, 82, 16),
        "Leg_FL_U": (-14, 86, 0), "Leg_FL_L": (10, 86, 0),
        "Leg_FR_U": ( 14, 86, 0), "Leg_FR_L": ( 4, 86, 0),
        "Leg_BL_U": (-18, 86, 0), "Leg_BL_L": (14, 86, 0),
        "Leg_BR_U": ( 16, 86, 0), "Leg_BR_L": ( 6, 86, 0),
    }, tr1=-42, tr2=-72, tl1=(16, 82, 12), tl2=(22, 82, 20))

    act_death = build_action(arm, bone_order, "Death", [
        (1, base), (7, d_recoil), (16, d_buckle), (26, d_flat), (36, d_flat),
    ], blend_name=f"{mesh_obj.name}_Death")
    calibrate_ground_frame(arm, mesh_obj, act_death[1], check_frame=32, from_frame=24)

    actions = [act_idle, act_walk, act_run, act_atk, act_death]

    # 6. Graze (72f loop @ 30fps): Natural foraging/grazing for Goat, Rhino & Mammoth!
    if mesh_obj.name == "Mob_Mountain_Goat":
        # Goat tilts forward slightly & drops neck/head steeply so muzzle reaches right down to grass
        # while all four hooves stay planted firmly near Z = 0.0!
        g_down = {
            "root_loc": (0.0, -0.02, 0.02),
            "Root": (16, 0, 0), "Spine_B": (8, 0, 0),
            "Neck": (72, 0, 0), "Head": (38, 0, 0),
            "Leg_FL_U": (-2, 0, 0), "Leg_FL_L": (0, 0, 0),
            "Leg_FR_U": ( 4, 0, 0), "Leg_FR_L": (0, 0, 0),
            "Leg_BL_U": (-2, 0, 0), "Leg_BR_U": (-2, 0, 0),
        }
        g_nibble_l = {
            "root_loc": (0.0, -0.03, 0.02),
            "Root": (18, 0, 2), "Spine_B": (9, 0, -2),
            "Neck": (74, 0, 12), "Head": (42, 0, 16),
            "Leg_FL_U": (-2, 0, 0), "Leg_FL_L": (0, 0, 0),
            "Leg_FR_U": ( 4, 0, 0), "Leg_FR_L": (0, 0, 0),
            "Leg_BL_U": (-2, 0, 0), "Leg_BR_U": (-2, 0, 0),
        }
        g_tug = {
            "root_loc": (0.0, -0.01, 0.01),
            "Root": (12, 0, 0), "Spine_B": (6, 0, 0),
            "Neck": (58, 0, 4), "Head": (24, 0, 6),
        }
        g_nibble_r = {
            "root_loc": (0.0, -0.03, 0.02),
            "Root": (18, 0, -2), "Spine_B": (9, 0, 2),
            "Neck": (74, 0, -12), "Head": (42, 0, -15),
            "Leg_FL_U": (-2, 0, 0), "Leg_FL_L": (0, 0, 0),
            "Leg_FR_U": ( 4, 0, 0), "Leg_FR_L": (0, 0, 0),
            "Leg_BL_U": (-2, 0, 0), "Leg_BR_U": (-2, 0, 0),
        }
        g_chew = {
            "root_loc": (0.0, 0.0, 0.0),
            "Root": (4, 0, 0), "Spine_B": (1, 0, 0),
            "Neck": (34, 0, -5), "Head": (16, 0, -4),
        }
        g_chew_nod = {
            "root_loc": (0.0, 0.0, 0.0),
            "Root": (4, 0, 0), "Spine_B": (1, 0, 0),
            "Neck": (38, 0, 4), "Head": (26, 0, 3),
        }
        act_graze = build_action(arm, bone_order, "Graze", [
            (1, g_down), (13, g_nibble_l), (22, g_tug), (34, g_nibble_r),
            (46, g_chew), (54, g_chew_nod), (62, g_chew), (72, g_down),
        ], blend_name=f"{mesh_obj.name}_Graze")
        for fchk in (13, 34):
            calibrate_ground_frame(arm, mesh_obj, act_graze[1], check_frame=fchk, from_frame=fchk)
        actions.append(act_graze)

    elif mesh_obj.name == "Mob_Rhino":
        # Heavy armored rhino sweeps its low wide muzzle steadily across grass tufts,
        # tugging gently upward to chew while keeping hooves planted flush at Z = 0.0!
        g_down = {
            "root_loc": (0.0, -0.02, 0.05),
            "Root": (6, 0, 0), "Spine_B": (2, 0, 0),
            "Neck": (32, 0, 0), "Head": (22, 0, 0),
            "Leg_FL_U": (-3, 0, 0), "Leg_FR_U": (3, 0, 0),
        }
        g_sweep_l = {
            "root_loc": (0.0, -0.03, 0.06),
            "Root": (7, 0, 2), "Spine_B": (2, 0, -2),
            "Neck": (34, 0, 12), "Head": (24, 0, 16),
            "Leg_FL_U": (-3, 0, 0), "Leg_FR_U": (3, 0, 0),
        }
        g_tug = {
            "root_loc": (0.0, 0.0, 0.02),
            "Root": (4, 0, 0), "Spine_B": (1, 0, 0),
            "Neck": (24, 0, 4), "Head": (12, 0, 5),
        }
        g_sweep_r = {
            "root_loc": (0.0, -0.03, 0.06),
            "Root": (7, 0, -2), "Spine_B": (2, 0, 2),
            "Neck": (34, 0, -13), "Head": (24, 0, -16),
            "Leg_FL_U": (-3, 0, 0), "Leg_FR_U": (3, 0, 0),
        }
        g_chew = {
            "root_loc": (0.0, 0.0, 0.0),
            "Root": (2, 0, 0), "Spine_B": (0, 0, 0),
            "Neck": (16, 0, -4), "Head": (8, 0, -4),
        }
        g_chew_nod = {
            "root_loc": (0.0, 0.0, 0.0),
            "Root": (2, 0, 0), "Spine_B": (0, 0, 0),
            "Neck": (20, 0, 3), "Head": (14, 0, 2),
        }
        act_graze = build_action(arm, bone_order, "Graze", [
            (1, g_down), (14, g_sweep_l), (24, g_tug), (36, g_sweep_r),
            (49, g_chew), (57, g_chew_nod), (65, g_chew), (72, g_down),
        ], blend_name=f"{mesh_obj.name}_Graze")
        actions.append(act_graze)

        # 7. Charge (42f): Paw-scrape telegraph -> explosive lunge -> grounded upward horn gore!
        c_tele = {
            "root_loc": (0.0, 0.22, -0.02),
            "Root": (10, 0, 0), "Spine_B": (-3, 0, 0),
            "Neck": (24, 0, 0), "Head": (30, 0, 0),
            "Leg_FL_U": (10, 0, 0), "Leg_FL_L": (6, 0, 0),
            "Leg_FR_U": (-24, 0, 0), "Leg_FR_L": (34, 0, 0),
            "Leg_BL_U": (-10, 0, 0), "Leg_BR_U": (-10, 0, 0),
        }
        c_scrape = {
            "root_loc": (0.0, 0.28, 0.11),
            "Root": (12, 0, -3), "Spine_B": (-4, 0, 2),
            "Neck": (26, 0, -4), "Head": (30, 0, -4),
            "Leg_FL_U": (12, 0, 0), "Leg_FL_L": (6, 0, 0),
            "Leg_FR_U": (26, 0, 0), "Leg_FR_L": (36, 0, 0),
            "Leg_BL_U": (-12, 0, 0), "Leg_BL_L": (6, 0, 0),
            "Leg_BR_U": (-12, 0, 0), "Leg_BR_L": (6, 0, 0),
        }
        c_lunge = {
            "root_loc": (0.0, -0.58, 0.08),
            "Root": (10, 0, 0), "Spine_B": (4, 0, 0),
            "Neck": (22, 0, 0), "Head": (28, 0, 0),
            "Leg_FL_U": (-34, 0, 0), "Leg_FL_L": (-12, 0, 0),
            "Leg_FR_U": (-30, 0, 0), "Leg_FR_L": (-10, 0, 0),
            "Leg_BL_U": ( 32, 0, 0), "Leg_BL_L": ( 22, 0, 0),
            "Leg_BR_U": ( 32, 0, 0), "Leg_BR_L": ( 22, 0, 0),
        }
        c_gore = {
            # Keep hind hooves planted at Z=0 while shoulders & horn snap explosively UP!
            "root_loc": (0.0, -0.72, -0.06),
            "Root": (-16, 0, 0), "Spine_B": (6, 0, 0),
            "Neck": (-30, 0, 0), "Head": (-42, 0, 0),
            "Leg_FL_U": (-22, 0, 0), "Leg_FL_L": (-6, 0, 0),
            "Leg_FR_U": (-22, 0, 0), "Leg_FR_L": (-6, 0, 0),
            "Leg_BL_U": ( 14, 0, 0), "Leg_BL_L": ( 4, 0, 0),
            "Leg_BR_U": ( 14, 0, 0), "Leg_BR_L": ( 4, 0, 0),
        }
        c_brake = {
            "root_loc": (0.0, -0.36, 0.02),
            "Root": (6, 0, 0), "Spine_B": (-2, 0, 0),
            "Neck": (8, 0, 0), "Head": (12, 0, 0),
            "Leg_FL_U": (-20, 0, 0), "Leg_FL_L": (-4, 0, 0),
            "Leg_FR_U": (-20, 0, 0), "Leg_FR_L": (-4, 0, 0),
            "Leg_BL_U": ( 12, 0, 0), "Leg_BR_U": (12, 0, 0),
        }
        act_charge = build_action(arm, bone_order, "Charge", [
            (1, base), (7, c_tele), (13, c_scrape), (20, c_lunge),
            (25, c_gore), (29, c_gore), (35, c_brake), (42, base),
        ], blend_name=f"{mesh_obj.name}_Charge")
        actions.append(act_charge)

    elif mesh_obj.name == "Mob_Mammoth":
        # Mammoth right-hand rule around +X: +rx swings trunk BACKWARD (+Y, toward mouth!),
        # -rx swings trunk FORWARD (-Y, out past tusks!).
        g_reach_l = bonus({
            "root_loc": (0.0, -0.02, 0.02),
            "Root": (5, 0, 0), "Spine_B": (1, 0, 0),
            "Neck": (12, 0, 6), "Head": (12, 0, 8),
            "Leg_FL_U": (-3, 0, 0), "Leg_FR_U": (3, 0, 0),
        }, tr1=(-10, 0, 18), tr2=(-14, 0, 28))  # Forward-down right to grass!
        g_sweep_r = bonus({
            "root_loc": (0.0, -0.03, 0.02),
            "Root": (5, 0, -2), "Spine_B": (1, 0, 2),
            "Neck": (13, 0, -6), "Head": (13, 0, -8),
            "Leg_FL_U": (-3, 0, 0), "Leg_FR_U": (3, 0, 0),
        }, tr1=(-10, 0, -18), tr2=(-14, 0, -28))
        g_pluck = bonus({
            "root_loc": (0.0, 0.0, 0.0),
            "Root": (2, 0, 0), "Spine_B": (0, 0, 0),
            "Neck": (6, 0, 0), "Head": (4, 0, 0),
        }, tr1=(10, 0, 0), tr2=(36, 0, 0))      # Pulling grass back toward chin!
        g_eat_in = bonus({
            "root_loc": (0.0, 0.0, 0.01),
            "Root": (-2, 0, 0), "Spine_B": (0, 0, 0),
            "Neck": (-4, 0, 2), "Head": (-5, 0, 2),
        }, tr1=(30, 0, 0), tr2=(98, 0, 0))      # Curled snugly BACK UNDER into mouth!
        g_chew = bonus({
            "root_loc": (0.0, 0.0, 0.01),
            "Root": (-1, 0, 0), "Spine_B": (0, 0, 0),
            "Neck": (2, 0, -2), "Head": (3, 0, -2),
        }, tr1=(22, 0, -4), tr2=(78, 0, -6))
        act_graze = build_action(arm, bone_order, "Graze", [
            (1, g_reach_l), (16, g_sweep_r), (28, g_pluck),
            (40, g_eat_in), (50, g_chew), (58, g_eat_in), (72, g_reach_l),
        ], blend_name=f"{mesh_obj.name}_Graze")
        actions.append(act_graze)

        # 7. Charge (45f): High war-trumpet rear -> drop giant tusks forward -> thunderous tusk-ram scoop!
        c_rear = bonus({
            "root_loc": (0.0, 0.28, -0.02),
            "Root": (-14, 0, 0), "Spine_B": (-4, 0, 0),
            "Neck": (-18, 0, 0), "Head": (-22, 0, 0),
            "Leg_FL_U": (-26, 0, 0), "Leg_FL_L": (18, 0, 0),
            "Leg_FR_U": (-26, 0, 0), "Leg_FR_L": (18, 0, 0),
            "Leg_BL_U": ( 8, 0, 0), "Leg_BL_L": ( 2, 0, 0),
            "Leg_BR_U": ( 8, 0, 0), "Leg_BR_L": ( 2, 0, 0),
        }, tr1=(-72, 0, 0), tr2=(-118, 0, 0))   # Trunk trumpeting high forward-up!
        c_drop = bonus({
            "root_loc": (0.0, -0.32, 0.04),
            "Root": (8, 0, 0), "Spine_B": (2, 0, 0),
            "Neck": (20, 0, 0), "Head": (24, 0, 0),
            "Leg_FL_U": (22, 0, 0), "Leg_FL_L": (24, 0, 0),
            "Leg_FR_U": (-24, 0, 0), "Leg_FR_L": (-8, 0, 0),
            "Leg_BL_U": (-20, 0, 0), "Leg_BL_L": (14, 0, 0),
            "Leg_BR_U": ( 24, 0, 0), "Leg_BR_L": (16, 0, 0),
        }, tr1=(26, 0, 0), tr2=(82, 0, 0))      # Trunk curled tightly back under jaw behind tusks!
        c_lunge = bonus({
            "root_loc": (0.0, -0.78, 0.12),
            "Root": (10, 0, 0), "Spine_B": (4, 0, 0),
            "Neck": (22, 0, 0), "Head": (26, 0, 0),
            "Leg_FL_U": (-30, 0, 0), "Leg_FL_L": (-10, 0, 0),
            "Leg_FR_U": (-26, 0, 0), "Leg_FR_L": (-8, 0, 0),
            "Leg_BL_U": ( 28, 0, 0), "Leg_BL_L": ( 20, 0, 0),
            "Leg_BR_U": ( 28, 0, 0), "Leg_BR_L": ( 20, 0, 0),
        }, tr1=(28, 0, 0), tr2=(86, 0, 0))
        c_gore = bonus({
            "root_loc": (0.0, -0.92, -0.06),
            "Root": (-14, 0, 0), "Spine_B": (6, 0, 0),
            "Neck": (-24, 0, 0), "Head": (-34, 0, 0),
            "Leg_FL_U": (-20, 0, 0), "Leg_FL_L": (-4, 0, 0),
            "Leg_FR_U": (-20, 0, 0), "Leg_FR_L": (-4, 0, 0),
            "Leg_BL_U": ( 12, 0, 0), "Leg_BL_L": ( 4, 0, 0),
            "Leg_BR_U": ( 12, 0, 0), "Leg_BR_L": ( 4, 0, 0),
        }, tr1=(-46, 0, 0), tr2=(-62, 0, 0))    # Huge upward tusk fling + trunk whip out front!
        c_brake = bonus({
            "root_loc": (0.0, -0.45, 0.02),
            "Root": (5, 0, 0), "Spine_B": (-2, 0, 0),
            "Neck": (6, 0, 0), "Head": (10, 0, 0),
            "Leg_FL_U": (-16, 0, 0), "Leg_FL_L": (-4, 0, 0),
            "Leg_FR_U": (-16, 0, 0), "Leg_FR_L": (-4, 0, 0),
            "Leg_BL_U": ( 10, 0, 0), "Leg_BR_U": (10, 0, 0),
        }, tr1=(14, 0, 0), tr2=(26, 0, 0))
        act_charge = build_action(arm, bone_order, "Charge", [
            (1, base), (9, c_rear), (17, c_drop), (22, c_lunge),
            (27, c_gore), (31, c_gore), (38, c_brake), (45, base),
        ], blend_name=f"{mesh_obj.name}_Charge")
        actions.append(act_charge)

    return actions


# ==============================================================================
# CONTACT SHEET & EXPORT
# ==============================================================================

def stitch_sheet(image_paths, out_path, cols=3, cell_w=380, cell_h=280):
    rows = math.ceil(len(image_paths) / cols)
    W, H = cols * cell_w, rows * cell_h
    canvas = [0.20] * (W * H * 4)
    for idx in range(W * H):
        canvas[idx * 4 + 3] = 1.0
    for i, path in enumerate(image_paths):
        img = bpy.data.images.load(path)
        iw, ih = img.size[0], img.size[1]
        px = list(img.pixels[:])
        col = i % cols
        row = rows - 1 - (i // cols)
        ox, oy = col * cell_w, row * cell_h
        for y in range(min(ih, cell_h)):
            sr = y * iw * 4
            dr = ((oy + y) * W + ox) * 4
            canvas[dr:dr + min(iw, cell_w) * 4] = px[sr:sr + min(iw, cell_w) * 4]
        bpy.data.images.remove(img)
    out = bpy.data.images.new("MobSheet", width=W, height=H, alpha=False)
    out.pixels.foreach_set(canvas)
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.open_mainfile(filepath=IN_BLEND)
    scene = bpy.context.scene
    scene.render.fps = 30

    # Remove studio backdrop temporarily while rigging/exporting so GLBs are 100% pure
    mob_entries = [
        ("Mob_Grizzly_Bear",  "mob_grizzly_bear.glb",  (-3.8, -3.4, 1.55), (0.0, -0.1, 0.80)),
        ("Mob_Mountain_Goat", "mob_mountain_goat.glb", (-2.6, -2.2, 1.15), (0.0, -0.1, 0.60)),
        ("Mob_Mountain_Lion", "mob_mountain_lion.glb", (-3.1, -2.4, 1.15), (0.0,  0.1, 0.55)),
        ("Mob_Sabertooth",    "mob_sabertooth.glb",    (-3.0, -2.6, 1.25), (0.0, -0.1, 0.62)),
        ("Mob_Rhino",         "mob_rhino.glb",         (-4.6, -4.0, 1.80), (0.0, -0.2, 0.95)),
        ("Mob_Mammoth",       "mob_mammoth.glb",       (-6.8, -5.8, 2.75), (0.0, -0.4, 1.55)),
    ]

    mobs_col = bpy.data.collections.get("Mobs_Faceted_LowPoly") or scene.collection
    rigged = []

    for mname, fname, cloc, ctgt in mob_entries:
        mesh_obj = bpy.data.objects.get(mname)
        old_arm = bpy.data.objects.get(mname + "_Rig")
        if mesh_obj is None or old_arm is None:
            print(f"SKIPPING missing mob: {mname}")
            continue

        arm, bone_order = rebuild_and_skin_mob(mesh_obj, old_arm, mobs_col)
        unw = sum(1 for v in mesh_obj.data.vertices if not v.groups)
        built = make_mob_animations(arm, mesh_obj, bone_order)

        # Push all 5 actions onto cleanly named NLA tracks (Idle/Walk/Run/Attack/Death)
        arm.animation_data.action = None
        for aname, act, (f0, f1) in built:
            tr = arm.animation_data.nla_tracks.new()
            tr.name = aname
            st = tr.strips.new(aname, int(f0), act)
            st.action_frame_start = f0
            st.action_frame_end = f1
            st.name = aname
            tr.mute = False

        print(f"Rigged & animated {mname}: bones={len(bone_order)}, unw={unw}, actions={[n for n, _, _ in built]}")

        # Export clean Godot .glb at world origin (0,0,0)
        bpy.ops.object.select_all(action='DESELECT')
        arm.select_set(True)
        mesh_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm
        out_glb = os.path.join(EXPORT_DIR, fname)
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
        # Sync directly into Godot demo project if it exists
        if os.path.isdir(DEMO_MOBS_DIR):
            shutil.copy2(out_glb, os.path.join(DEMO_MOBS_DIR, fname))

        rigged.append((mname, arm, mesh_obj, {n: a for n, a, _ in built}, cloc, ctgt))

    # Save animated .blend with all 6 rigs spread neatly in lineup!
    lineup_x = [-4.6, -2.6, -0.8, 1.2, 3.6, 7.2]
    for (mname, arm, mesh_obj, amap, _, _), lx in zip(rigged, lineup_x):
        arm.location = (lx, 0.0, 0.0)
        arm.animation_data.action = amap["Idle"]
    scene.frame_start = 1
    scene.frame_end = 60
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

    # Render 6x3 verification contact sheet (Walk, Attack, Death for EVERY animal!)
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.filter_size = 0.01
    scene.render.resolution_x = 380
    scene.render.resolution_y = 280
    cam = scene.camera
    if cam is None:
        cd = bpy.data.cameras.new("VerifyCam")
        cam = bpy.data.objects.new("VerifyCam", cd)
        scene.collection.objects.link(cam)
        scene.camera = cam
    cam.data.lens = 42.0

    # Hide backdrop grass clutter so death pose reads crisply
    for o in bpy.data.objects:
        if o.name.startswith("plant_"):
            o.hide_render = True

    tmps = []
    for mname, arm, mesh_obj, amap, cloc, ctgt in rigged:
        # Isolate this mob at origin
        for _, o_arm, o_mesh, _, _, _ in rigged:
            vis = (o_arm == arm)
            o_arm.hide_render = not vis
            o_mesh.hide_render = not vis
        arm.location = (0.0, 0.0, 0.0)
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True

        atk_f = 15 if mname in ("Mob_Grizzly_Bear", "Mob_Mountain_Lion", "Mob_Sabertooth") else 13
        for aname, frame in [("Walk", 1), ("Attack", atk_f), ("Death", 32)]:
            arm.animation_data.action = amap[aname]
            scene.frame_set(frame)
            cpos = Vector(cloc)
            ct = Vector(ctgt)
            if aname == "Death":
                cpos = Vector((cloc[0] * 1.15, cloc[1] * 0.9, cloc[2] * 1.6))
                ct = Vector((0.0, 0.0, ctgt[2] * 0.35))
            elif aname == "Attack" and mname in ("Mob_Grizzly_Bear", "Mob_Mountain_Lion", "Mob_Sabertooth"):
                cpos = Vector((cloc[0] * 1.38, cloc[1] * 1.15 - 0.55, cloc[2] * 1.25 + 0.30))
                ct = Vector((0.0, -0.58, ctgt[2] * 1.18))
            cam.location = cpos
            cam.rotation_euler = (ct - cpos).to_track_quat('-Z', 'Y').to_euler()
            p = os.path.join(RENDER_DIR, f"_tmp_mob_{mname}_{aname}.png")
            scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            tmps.append(p)
            print(f"Rendered {mname} {aname}@{frame} min_z={get_mesh_world_min_z(mesh_obj):.3f}")

    stitch_sheet(tmps, SHEET_OUT, cols=3, cell_w=380, cell_h=280)
    for p in tmps:
        try:
            os.remove(p)
        except OSError:
            pass

    # Dedicated side-profile verification contact sheet (4x3 = 12 crisp frames, zero clipping!)
    gc_specs = [
        ("Mob_Mountain_Goat", [("Graze", 13), ("Graze", 34), ("Graze", 46)]),
        ("Mob_Rhino",         [("Graze", 14), ("Charge", 13), ("Charge", 25)]),
        ("Mob_Mammoth",       [("Graze", 16), ("Graze", 40), ("Charge", 9)]),
        ("Mob_Mammoth",       [("Charge", 17), ("Charge", 22), ("Charge", 27)]),
    ]
    gc_map = {mname: (arm, mesh_obj, amap, cloc, ctgt) for mname, arm, mesh_obj, amap, cloc, ctgt in rigged}
    gc_tmps = []
    gc_cams = {
        "Mob_Mountain_Goat": ((-2.9, -0.5, 0.72), (0.0, -0.30, 0.48)),
        "Mob_Rhino":         ((-5.8, -1.2, 1.25), (0.0, -0.75, 0.85)),
        "Mob_Mammoth":       ((-9.4, -2.0, 2.15), (0.0, -1.20, 1.45)),
    }
    for mname, shots in gc_specs:
        if mname not in gc_map:
            continue
        arm, mesh_obj, amap, _, _ = gc_map[mname]
        for _, o_arm, o_mesh, _, _, _ in rigged:
            vis = (o_arm == arm)
            o_arm.hide_render = not vis
            o_mesh.hide_render = not vis
        arm.location = (0.0, 0.0, 0.0)
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        cpos = Vector(gc_cams[mname][0])
        ct = Vector(gc_cams[mname][1])
        cam.location = cpos
        cam.rotation_euler = (ct - cpos).to_track_quat('-Z', 'Y').to_euler()
        for aname, frame in shots:
            arm.animation_data.action = amap[aname]
            scene.frame_set(frame)
            p = os.path.join(RENDER_DIR, f"_tmp_gc_{mname}_{aname}_{frame}.png")
            scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            gc_tmps.append(p)
            print(f"GC Rendered {mname} {aname}@{frame} min_z={get_mesh_world_min_z(mesh_obj):.3f}")

    stitch_sheet(gc_tmps, GRAZE_CHARGE_SHEET_OUT, cols=3, cell_w=380, cell_h=280)
    for p in gc_tmps:
        try:
            os.remove(p)
        except OSError:
            pass

    # Dedicated 3x4 verification sheet for Pounce & Bite (Sabertooth, Mountain Lion, Grizzly Bear)
    # Columns: Crouch@9 | Airborne Pounce@15 | Slam Bite@21 | Bite-Shake Tear@25
    pb_cams = {
        "Mob_Sabertooth":    ((-4.2, -1.6, 1.05), (0.0, -0.55, 0.62)),
        "Mob_Mountain_Lion": ((-4.3, -1.6, 0.98), (0.0, -0.58, 0.56)),
        "Mob_Grizzly_Bear":  ((-5.2, -2.0, 1.48), (0.0, -0.62, 0.88)),
    }
    pb_tmps = []
    for mname in ("Mob_Sabertooth", "Mob_Mountain_Lion", "Mob_Grizzly_Bear"):
        if mname not in gc_map:
            continue
        arm, mesh_obj, amap, _, _ = gc_map[mname]
        for _, o_arm, o_mesh, _, _, _ in rigged:
            vis = (o_arm == arm)
            o_arm.hide_render = not vis
            o_mesh.hide_render = not vis
        arm.location = (0.0, 0.0, 0.0)
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        cpos = Vector(pb_cams[mname][0])
        ct = Vector(pb_cams[mname][1])
        cam.location = cpos
        cam.rotation_euler = (ct - cpos).to_track_quat('-Z', 'Y').to_euler()
        arm.animation_data.action = amap["Attack"]
        for frame in (9, 15, 21, 25):
            scene.frame_set(frame)
            p = os.path.join(RENDER_DIR, f"_tmp_pb_{mname}_{frame}.png")
            scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            pb_tmps.append(p)
            print(f"PB Rendered {mname} Attack@{frame} min_z={get_mesh_world_min_z(mesh_obj):.3f}")

    stitch_sheet(pb_tmps, POUNCE_BITE_SHEET_OUT, cols=4, cell_w=380, cell_h=280)
    for p in pb_tmps:
        try:
            os.remove(p)
        except OSError:
            pass
    print("DONE! Saved:", OUT_BLEND, SHEET_OUT, GRAZE_CHARGE_SHEET_OUT, POUNCE_BITE_SHEET_OUT)


if __name__ == "__main__":
    main()
