import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix, Quaternion

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL COMBAT ANIMATION SUITE (12 ACTIONS, 30 FPS)
# Input:  D:\UIT\NamBonUIT\primalps1\player_caveman_mixamo.fbx (25-bone rig)
# Output:
#   - D:\UIT\NamBonUIT\primalps1\blender\primal_caveman_animated.blend
#   - D:\UIT\NamBonUIT\primalps1\exports\characters\player_caveman_animated.glb
#   - D:\UIT\NamBonUIT\primalps1\renders\preview_caveman_anims.png (3x4 all actions)
#   - D:\UIT\NamBonUIT\primalps1\renders\preview_spear_combat.png (2x3 spear closeups)
#
# Key upgrades from Far Cry Primal combat research + analytical 2-bone IK:
#   - EXACT weapon axis alignment: RightHand local +Y == spear/knife blade direction
#     so Godot BoneAttachment3D uses rotation = (0, 0, 0) with ZERO skew!
#   - Spear_Idle / Spear_Walk / Spear_Run: Hip-level horizontal ready carry (blade
#     cleanly forward/above ground, never stabbing dirt!)
#   - Spear_Thrust: TRUE TWO-HANDED grip (LeftHand slides onto front balance point,
#     RightHand draws butt back in bladed torso coil -> explosive 4-frame linear
#     "pool-cue" thrust straight down -Y -> 3-frame hold -> recover to hip-carry!)
#   - Spear_Throw: Overhead javelin aim coil -> 4-frame whip release -> follow-through
#   - Knife_Slash: Snappy 1H diagonal slash (fast anticipation, 90+ deg sweep arc)
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
INPUT_FBX = os.path.join(BASE_DIR, "player_caveman_mixamo.fbx")
KNIFE_GLB = os.path.join(BASE_DIR, "exports", "weapons", "weapon_stone_knife.glb")
SPEAR_GLB = os.path.join(BASE_DIR, "exports", "weapons", "weapon_stone_spear.glb")

BLEND_OUT = os.path.join(BASE_DIR, "blender", "primal_caveman_animated.blend")
GLB_OUT = os.path.join(BASE_DIR, "exports", "characters", "player_caveman_animated.glb")
RENDER_DIR = os.path.join(BASE_DIR, "renders")
SHEET_ALL_OUT = os.path.join(RENDER_DIR, "preview_caveman_anims.png")
SHEET_SPEAR_OUT = os.path.join(RENDER_DIR, "preview_spear_combat.png")

os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)

BONE_ORDER = [
    "mixamorig:Hips",
    "mixamorig:Spine",
    "mixamorig:Spine1",
    "mixamorig:Spine2",
    "mixamorig:Neck",
    "mixamorig:Head",
    "mixamorig:LeftShoulder",
    "mixamorig:LeftArm",
    "mixamorig:LeftForeArm",
    "mixamorig:LeftHand",
    "mixamorig:RightShoulder",
    "mixamorig:RightArm",
    "mixamorig:RightForeArm",
    "mixamorig:RightHand",
    "mixamorig:LeftUpLeg",
    "mixamorig:LeftLeg",
    "mixamorig:LeftFoot",
    "mixamorig:LeftToeBase",
    "mixamorig:RightUpLeg",
    "mixamorig:RightLeg",
    "mixamorig:RightFoot",
    "mixamorig:RightToeBase",
]

# Bone name shortcuts
H   = "mixamorig:Hips"
S0  = "mixamorig:Spine"
S1  = "mixamorig:Spine1"
S2  = "mixamorig:Spine2"
NK  = "mixamorig:Neck"
HD  = "mixamorig:Head"
LS  = "mixamorig:LeftShoulder"
LA  = "mixamorig:LeftArm"
LF  = "mixamorig:LeftForeArm"
LH  = "mixamorig:LeftHand"
RS  = "mixamorig:RightShoulder"
RA  = "mixamorig:RightArm"
RF  = "mixamorig:RightForeArm"
RH  = "mixamorig:RightHand"
LU  = "mixamorig:LeftUpLeg"
LL  = "mixamorig:LeftLeg"
LFT = "mixamorig:LeftFoot"
LT  = "mixamorig:LeftToeBase"
RU  = "mixamorig:RightUpLeg"
RL  = "mixamorig:RightLeg"
RFT = "mixamorig:RightFoot"
RT  = "mixamorig:RightToeBase"


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def w_euler(rx=0.0, ry=0.0, rz=0.0):
    """World-space rotation matrix (degrees, XYZ).
    Character faces -Y, UP = +Z, Left = +X, Right = -X:
      +rx: Spine/Head forward | Legs back / Knee bend back | Arms back
      -rx: Spine/Head back    | Legs forward              | Arms forward
      +ry: LeftArm lower      | RightArm raise
      -ry: LeftArm raise      | RightArm lower
      +rz: Turn LEFT (+X)     | -rz: Turn RIGHT (-X)
    """
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix()


def compose_pose(base, overrides):
    d = dict(base)
    for k, v in overrides.items():
        d[k] = v
    return d


def solve_2bone_ik(shoulder_pos, target_pos, pole_dir, l1, l2):
    """Analytical 2-bone IK returning (elbow_world, clamped_hand_world)."""
    d_vec = target_pos - shoulder_pos
    d = d_vec.length
    if d < 1e-5:
        d_vec = Vector((0.0, -1.0, 0.0))
        d = 1.0
    d_min = abs(l1 - l2) + 0.015
    d_max = (l1 + l2) - 0.008
    d_clamped = clamp(d, d_min, d_max)
    fwd = d_vec / d

    cos_a = clamp((l1 * l1 + d_clamped * d_clamped - l2 * l2) / (2.0 * l1 * d_clamped), -1.0, 1.0)
    ang = math.acos(cos_a)

    bend = pole_dir - fwd * pole_dir.dot(fwd)
    if bend.length < 1e-4:
        bend = Vector((0.0, 0.0, -1.0)) - fwd * (-fwd.z)
    if bend.length < 1e-4:
        bend = Vector((1.0, 0.0, 0.0))
    bend.normalize()

    elbow = shoulder_pos + fwd * (l1 * math.cos(ang)) + bend * (l1 * math.sin(ang))
    hand_target = shoulder_pos + fwd * d_clamped
    return elbow, hand_target


def swing_align_matrix(rest_dir, target_dir, up_hint=None):
    """Compute world rotation matrix swinging rest_dir -> target_dir cleanly."""
    r = rest_dir.normalized()
    t = target_dir.normalized()
    q = r.rotation_difference(t)
    return q.to_matrix()


def align_bone_y_to_world_dir(b_rest_world, target_dir, ref_up=Vector((0.0, 0.0, 1.0))):
    """
    Build exact target world rotation matrix whose local +Y axis == target_dir.normalized(),
    preserving twist neatly so weapons with blade along +Y never flip sideways!
    """
    y_axis = target_dir.normalized()
    up = ref_up
    if abs(y_axis.dot(up)) > 0.94:
        up = Vector((0.0, -1.0, 0.0))
    x_axis = y_axis.cross(up).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    return Matrix((
        (x_axis.x, y_axis.x, z_axis.x),
        (x_axis.y, y_axis.y, z_axis.y),
        (x_axis.z, y_axis.z, z_axis.z),
    ))


def apply_pose_world(arm, pose_dict, frame, keyframe=True):
    """
    Evaluate a complete pose from root to leaf in world space, with optional
    ANALYTICAL 2-BONE IK for RightArm/RightHand and LeftArm/LeftHand!

    Special keys inside pose_dict:
      'hips_loc': (dx, dy, dz) world offset from rest Hips
      'ik_r': (hand_world_pos, pole_world_dir, weapon_world_dir)
              -> Locks RightHand cleanly onto hand_world_pos and aims
                 RightHand local +Y EXACTLY along weapon_world_dir!
      'ik_l': (hand_world_pos, pole_world_dir)
              -> Locks LeftHand cleanly onto hand_world_pos (e.g. front grip of spear!)
      'ik_l_on_spear': (spacing_m, pole_world_dir)
              -> Computes LeftHand target directly on the EXACT spear line:
                 actual_right_hand_pos + weapon_dir * spacing_m (0.000m wobble!)
      'weapon_dir_r': (dx, dy, dz) -> Even without IK, aim RightHand +Y along dir
    """
    arm_mw = arm.matrix_world
    arm_mw3 = arm_mw.to_3x3().normalized()
    arm_inv3 = arm_mw3.inverted()

    posed_arm_rot = {}
    posed_world_head = {}
    posed_world_rot = {}

    # Precompute rest world lengths & directions for exact IK
    def rest_world_head(bn):
        return arm_mw @ arm.data.bones[bn].head_local

    def rest_world_tail(bn):
        return arm_mw @ arm.data.bones[bn].tail_local

    def fk_world_pos(bname):
        pb = arm.pose.bones[bname]
        if pb.parent is None:
            dx, dy, dz = pose_dict.get("hips_loc", (0.0, 0.0, 0.0))
            return rest_world_head(bname) + Vector((dx, dy, dz))
        pname = pb.parent.name
        offset_rest_local = pb.parent.bone.matrix_local.to_3x3().inverted() @ (
            pb.bone.head_local - pb.parent.bone.head_local
        )
        return posed_world_head[pname] + (posed_world_rot[pname] @ offset_rest_local)

    def commit_bone(bname, r_target_world, world_head=None):
        pb = arm.pose.bones[bname]
        pb.rotation_mode = 'QUATERNION'
        b_rest_arm = pb.bone.matrix_local.to_3x3().normalized()
        r_target_arm = arm_inv3 @ r_target_world
        if pb.parent and pb.parent.name in posed_arm_rot:
            p_rest_arm = pb.parent.bone.matrix_local.to_3x3().normalized()
            r_rest_rel = p_rest_arm.inverted() @ b_rest_arm
            p_posed_arm = posed_arm_rot[pb.parent.name]
            r_basis = r_rest_rel.inverted() @ p_posed_arm.inverted() @ r_target_arm
        else:
            r_basis = b_rest_arm.inverted() @ r_target_arm

        posed_arm_rot[bname] = r_target_arm
        posed_world_rot[bname] = r_target_world
        posed_world_head[bname] = world_head if world_head is not None else fk_world_pos(bname)
        pb.rotation_quaternion = r_basis.to_quaternion().normalized()
        if bname == H:
            dx, dy, dz = pose_dict.get("hips_loc", (0.0, 0.0, 0.0))
            pb.location = b_rest_arm.inverted() @ (arm_inv3 @ Vector((dx, dy, dz)))
            if keyframe:
                pb.keyframe_insert("location", frame=frame)
        if keyframe:
            pb.keyframe_insert("rotation_quaternion", frame=frame)

    def solve_arm_ik(upper_bn, fore_bn, hand_bn, target_pos, pole_dir, hand_dir=None, hand_up=Vector((0, 0, 1))):
        s_pos = fk_world_pos(upper_bn)
        l1 = (rest_world_head(fore_bn) - rest_world_head(upper_bn)).length
        l2 = (rest_world_head(hand_bn) - rest_world_head(fore_bn)).length
        elbow_pos, hand_pos = solve_2bone_ik(s_pos, Vector(target_pos), Vector(pole_dir), l1, l2)

        # Upper arm: swing rest head->tail vector to shoulder->elbow
        u_rest_world = arm_mw3 @ arm.data.bones[upper_bn].matrix_local.to_3x3().normalized()
        u_rest_dir = (rest_world_head(fore_bn) - rest_world_head(upper_bn)).normalized()
        u_rot = swing_align_matrix(u_rest_dir, elbow_pos - s_pos) @ u_rest_world
        commit_bone(upper_bn, u_rot, world_head=s_pos)

        # Forearm: swing rest fore dir to elbow->hand
        f_rest_world = arm_mw3 @ arm.data.bones[fore_bn].matrix_local.to_3x3().normalized()
        f_rest_dir = (rest_world_head(hand_bn) - rest_world_head(fore_bn)).normalized()
        f_rot = swing_align_matrix(f_rest_dir, hand_pos - elbow_pos) @ f_rest_world
        commit_bone(fore_bn, f_rot, world_head=elbow_pos)

        # Hand: align local +Y EXACTLY along hand_dir (weapon blade axis!)
        h_rest_world = arm_mw3 @ arm.data.bones[hand_bn].matrix_local.to_3x3().normalized()
        if hand_dir is not None:
            h_rot = align_bone_y_to_world_dir(h_rest_world, Vector(hand_dir), ref_up=hand_up)
        else:
            h_rot = swing_align_matrix(f_rest_dir, hand_pos - elbow_pos) @ h_rest_world
        commit_bone(hand_bn, h_rot, world_head=hand_pos)
        return hand_pos

    # 1. Core torso & head first (world-euler FK)
    core_bones = [H, S0, S1, S2, NK, HD, LS, RS]
    for bname in core_bones:
        b_rest_world = arm_mw3 @ arm.data.bones[bname].matrix_local.to_3x3().normalized()
        rx, ry, rz = pose_dict.get(bname, (0.0, 0.0, 0.0))
        commit_bone(bname, w_euler(rx, ry, rz) @ b_rest_world)

    # 2. Right Arm (solve BEFORE left arm so ik_l_on_spear locks onto exact actual RightHand!)
    actual_rh_pos = None
    actual_weapon_dir = None
    if "ik_r" in pose_dict:
        r_tgt, r_pole, w_dir = pose_dict["ik_r"]
        # Optional relative-to-hips offset support: tuple of length 3
        actual_weapon_dir = Vector(w_dir).normalized()
        r_up = Vector(pose_dict.get("weapon_up_r", (0.0, 0.0, 1.0)))
        actual_rh_pos = solve_arm_ik(RA, RF, RH, r_tgt, r_pole, hand_dir=actual_weapon_dir, hand_up=r_up)
    else:
        for bname in (RA, RF, RH):
            b_rest_world = arm_mw3 @ arm.data.bones[bname].matrix_local.to_3x3().normalized()
            if bname == RH and "weapon_dir_r" in pose_dict:
                r_up = Vector(pose_dict.get("weapon_up_r", (0.0, 0.0, 1.0)))
                commit_bone(bname, align_bone_y_to_world_dir(b_rest_world, Vector(pose_dict["weapon_dir_r"]), ref_up=r_up))
            else:
                rx, ry, rz = pose_dict.get(bname, (0.0, 0.0, 0.0))
                commit_bone(bname, w_euler(rx, ry, rz) @ b_rest_world)
        actual_rh_pos = posed_world_head[RH]

    # 3. Left Arm (supports exact ik_l_on_spear OR explicit ik_l OR regular FK)
    if "ik_l_on_spear" in pose_dict and actual_weapon_dir is not None:
        spacing, l_pole = pose_dict["ik_l_on_spear"]
        l_tgt = actual_rh_pos + actual_weapon_dir * spacing
        solve_arm_ik(LA, LF, LH, l_tgt, l_pole, hand_dir=actual_weapon_dir)
    elif "ik_l" in pose_dict:
        l_tgt, l_pole = pose_dict["ik_l"]
        solve_arm_ik(LA, LF, LH, l_tgt, l_pole)
    else:
        for bname in (LA, LF, LH):
            b_rest_world = arm_mw3 @ arm.data.bones[bname].matrix_local.to_3x3().normalized()
            rx, ry, rz = pose_dict.get(bname, (0.0, 0.0, 0.0))
            commit_bone(bname, w_euler(rx, ry, rz) @ b_rest_world)

    # 4. Legs (world-euler FK)
    for bname in (LU, LL, LFT, LT, RU, RL, RFT, RT):
        b_rest_world = arm_mw3 @ arm.data.bones[bname].matrix_local.to_3x3().normalized()
        rx, ry, rz = pose_dict.get(bname, (0.0, 0.0, 0.0))
        commit_bone(bname, w_euler(rx, ry, rz) @ b_rest_world)

    return actual_rh_pos, posed_world_head.get(LH), actual_weapon_dir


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


def build_action(arm, name, keyframes, interpolation='BEZIER', end_frame=None):
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act

    for frame, pose in keyframes:
        apply_pose_world(arm, pose, frame, keyframe=True)

    for fc in get_action_fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = interpolation
            if interpolation == 'BEZIER':
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
        fc.update()

    f_min = keyframes[0][0]
    f_max = end_frame if end_frame is not None else keyframes[-1][0]
    return act, (f_min, f_max)


def restore_ps1_materials(mesh_obj):
    for mat in mesh_obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        for n in mat.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image is not None:
                n.interpolation = 'Closest'
    for p in mesh_obj.data.polygons:
        p.use_smooth = False


def get_mesh_world_min_z(mesh_obj):
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    eval_obj = mesh_obj.evaluated_get(deps)
    eval_mesh = eval_obj.to_mesh()
    mw = eval_obj.matrix_world
    min_z = min((mw @ v.co).z for v in eval_mesh.vertices)
    eval_obj.to_mesh_clear()
    return min_z


# ==============================================================================
# POSE LIBRARY — FAR CRY PRIMAL HIP-CARRY & TWO-HANDED SPEAR BIOMECHANICS
# ==============================================================================

# Relaxed hunter base (used for bare hands & knife)
IDLE_BASE = {
    "hips_loc": (0.0, 0.0, -0.02),
    H:   ( 2,  0,  0),
    S0:  ( 4,  0,  0),
    S1:  ( 3,  0,  0),
    S2:  ( 2,  0,  0),
    NK:  (-3,  0,  0),
    HD:  (-4,  0,  0),
    LA:  (-6,  28,  0),
    LF:  (-26, 22,  0),
    LH:  (-22, 18,  0),
    RA:  (-6, -28,  0),
    RF:  (-26,-22,  0),
    RH:  (-22,-18,  0),
    LU:  (-8,   2,  0),
    LL:  ( 14,  0,  0),
    LFT: (-6,   0,  0),
    RU:  (-8,  -2,  0),
    RL:  ( 14,  0,  0),
    RFT: (-6,   0,  0),
}

# Far Cry Primal HIP-CARRY SPEAR STANCE ("cầm ngang hông"):
# Spear carried horizontally at right waist/hip (~0.94m high), blade angled cleanly forward
# and slightly up (~9 deg) — NEVER pointing down into the ground!
SPEAR_HIP_DIR = Vector((-0.02, -0.988, 0.15)).normalized()
SPEAR_IDLE = compose_pose(IDLE_BASE, {
    "hips_loc": (0.0, 0.0, -0.03),
    H:  (3, 0, -6),
    S0: (4, 0,  3),
    S1: (4, 0,  3),
    S2: (2, 0,  3),
    NK: (-3, 0, 0),
    HD: (-4, 0, 0),
    # Right hand locked firmly at right hip carrying spear horizontally forward!
    "ik_r": (Vector((-0.30, -0.04, 0.94)), Vector((-0.65, 0.55, -0.55)), SPEAR_HIP_DIR),
    # Left arm relaxed forward-left counter-balance
    "ik_l": (Vector((0.32, -0.16, 0.98)), Vector((0.75, 0.35, -0.60))),
    LU: (-10, 2, 0), LL: (18, 0, 0), LFT: (-8, 0, 0),
    RU: (  4,-2, 0), RL: (12, 0, 0), RFT: (-12, 0, 0),
})


def make_all_animations(arm):
    actions = []

    # ------------------------------------------------------------------
    # 1. Idle (60f loop): Breathing bare-hand/knife hunter stance
    # ------------------------------------------------------------------
    idle_inhale = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.0, -0.012),
        S1: (1, 0, 2), S2: (-1, 0, 3),
        LS: (0, -4, 0), RS: (0, 4, 0),
        LA: (-8, 25, 0), RA: (-8, -25, 0),
        LF: (-30, 20, 0), RF: (-30, -20, 0),
        HD: (-5, 0, 8),
        LL: (11, 0, 0), RL: (11, 0, 0),
        LFT: (-3, 0, 0), RFT: (-3, 0, 0),
    })
    idle_exhale = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.0, -0.030),
        S0: (5, 0, -2), S1: (5, 0, -2), S2: (4, 0, -3),
        LS: (0, 3, 0), RS: (0, -3, 0),
        LA: (-4, 30, 0), RA: (-4, -30, 0),
        LF: (-24, 24, 0), RF: (-24, -24, 0),
        HD: (-2, 0, -10),
        LU: (-10, 2, 0), RU: (-10, -2, 0),
        LL: (17, 0, 0), RL: (17, 0, 0),
        LFT: (-7, 0, 0), RFT: (-7, 0, 0),
    })
    actions.append(build_action(arm, "Idle", [
        (1, IDLE_BASE), (16, idle_inhale), (31, IDLE_BASE), (46, idle_exhale), (60, IDLE_BASE),
    ]))

    # ------------------------------------------------------------------
    # 2. Spear_Idle (60f loop): Horizontal HIP-CARRY ready stance + breathing!
    # ------------------------------------------------------------------
    sp_idle_in = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.0, 0.0, -0.015),
        S1: (2, 0, 5), S2: (0, 0, 6), HD: (-5, 0, 6),
        "ik_r": (Vector((-0.31, -0.06, 0.965)), Vector((-0.65, 0.55, -0.55)), Vector((-0.03, -0.97, 0.22)).normalized()),
        "ik_l": (Vector((0.32, -0.20, 1.00)), Vector((0.75, 0.35, -0.60))),
        LL: (15, 0, 0), RL: (9, 0, 0), LFT: (-5, 0, 0), RFT: (-9, 0, 0),
    })
    sp_idle_out = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.0, 0.0, -0.042),
        S1: (5, 0, 2), S2: (4, 0, 2), HD: (-3, 0, -8),
        "ik_r": (Vector((-0.31, -0.04, 0.925)), Vector((-0.65, 0.55, -0.55)), Vector((-0.05, -0.985, 0.16)).normalized()),
        "ik_l": (Vector((0.34, -0.16, 0.96)), Vector((0.75, 0.35, -0.60))),
        LL: (20, 0, 0), RL: (14, 0, 0), LFT: (-10, 0, 0), RFT: (-14, 0, 0),
    })
    actions.append(build_action(arm, "Spear_Idle", [
        (1, SPEAR_IDLE), (16, sp_idle_in), (31, SPEAR_IDLE), (46, sp_idle_out), (60, SPEAR_IDLE),
    ]))

    # ------------------------------------------------------------------
    # 3. Walk (32f loop) & Spear_Walk (32f loop, horizontal hip carry!)
    # ------------------------------------------------------------------
    w_contact_l = {
        "hips_loc": (0.0, 0.0, -0.035),
        H: (3, 3, -7), S0: (5, 0, 4), S1: (4, 0, 6), S2: (2, 0, 8), NK: (-3, 0, -4), HD: (-4, 0, -6),
        LA: (22, 30, 0), LF: (-10, 26, 0), RA: (-32, -26, 0), RF: (-58, -16, 0),
        LU: (-28, 0, 0), LL: (10, 0, 0), LFT: (-10, 0, 0),
        RU: ( 22, 0, 0), RL: (22, 0, 0), RFT: ( 22, 0, 0),
    }
    w_pass_l = {
        "hips_loc": (0.0, 0.0, 0.012),
        H: (2, -2, 0), S0: (5, 0, 0), S1: (4, 0, 0), S2: (2, 0, 0), NK: (-3, 0, 0), HD: (-4, 0, 0),
        LA: (-2, 30, 0), LF: (-24, 24, 0), RA: (-4, -30, 0), RF: (-28, -22, 0),
        LU: ( -6, 0, 0), LL: ( 8, 0, 0), LFT: (-2, 0, 0),
        RU: (-20, 0, 0), RL: (42, 0, 0), RFT: (-8, 0, 0),
    }
    w_contact_r = {
        "hips_loc": (0.0, 0.0, -0.035),
        H: (3, -3, 7), S0: (5, 0, -4), S1: (4, 0, -6), S2: (2, 0, -8), NK: (-3, 0, 4), HD: (-4, 0, 6),
        LA: (-32, 26, 0), LF: (-58, 16, 0), RA: (22, -30, 0), RF: (-10, -26, 0),
        LU: ( 22, 0, 0), LL: (22, 0, 0), LFT: ( 22, 0, 0),
        RU: (-28, 0, 0), RL: (10, 0, 0), RFT: (-10, 0, 0),
    }
    w_pass_r = {
        "hips_loc": (0.0, 0.0, 0.012),
        H: (2, 2, 0), S0: (5, 0, 0), S1: (4, 0, 0), S2: (2, 0, 0), NK: (-3, 0, 0), HD: (-4, 0, 0),
        LA: (-4, 30, 0), LF: (-28, 22, 0), RA: (-2, -30, 0), RF: (-24, -24, 0),
        LU: (-20, 0, 0), LL: (42, 0, 0), LFT: (-8, 0, 0),
        RU: ( -6, 0, 0), RL: ( 8, 0, 0), RFT: (-2, 0, 0),
    }
    actions.append(build_action(arm, "Walk", [
        (1, w_contact_l), (9, w_pass_l), (17, w_contact_r), (25, w_pass_r), (33, w_contact_l),
    ], end_frame=32))

    def with_hip_spear(base_p, dy_bob, dz_bob, pitch_off=0.0):
        return compose_pose(base_p, {
            "ik_r": (
                Vector((-0.32, -0.05 + dy_bob, 0.94 + dz_bob)),
                Vector((-0.65, 0.55, -0.55)),
                Vector((-0.05, -0.98, 0.18 + pitch_off)).normalized(),
            ),
        })

    actions.append(build_action(arm, "Spear_Walk", [
        (1,  with_hip_spear(w_contact_l, -0.05, -0.02, -0.03)),
        (9,  with_hip_spear(w_pass_l,     0.00,  0.02,  0.02)),
        (17, with_hip_spear(w_contact_r,  0.05, -0.02, -0.03)),
        (25, with_hip_spear(w_pass_r,     0.00,  0.02,  0.02)),
        (33, with_hip_spear(w_contact_l, -0.05, -0.02, -0.03)),
    ], end_frame=32))

    # ------------------------------------------------------------------
    # 4. Run (20f loop) & Spear_Run (20f loop, low-right horizontal carry)
    # ------------------------------------------------------------------
    r_stride_l = {
        "hips_loc": (0.0, 0.0, 0.03),
        H: (8, 4, -12), S0: (12, 0, 8), S1: (10, 0, 10), S2: (8, 0, 12), NK: (-12, 0, -6), HD: (-14, 0, -8),
        LA: (48, 24, 0), LF: (-35, 16, 0), RA: (-58, -20, 0), RF: (-108, -12, 0),
        LU: (-52, 0, 0), LL: (28, 0, 0), LFT: (-10, 0, 0),
        RU: ( 40, 0, 0), RL: (58, 0, 0), RFT: ( 30, 0, 0),
    }
    r_mid_l = {
        "hips_loc": (0.0, 0.0, -0.05),
        H: (10, 0, 0), S0: (12, 0, 0), S1: (10, 0, 0), S2: (8, 0, 0), NK: (-12, 0, 0), HD: (-14, 0, 0),
        LA: (6, 24, 0), LF: (-78, 16, 0), RA: (6, -24, 0), RF: (-78, -16, 0),
        LU: (-12, 0, 0), LL: (26, 0, 0), LFT: (-12, 0, 0),
        RU: (-42, 0, 0), RL: (82, 0, 0), RFT: ( 12, 0, 0),
    }
    r_stride_r = {
        "hips_loc": (0.0, 0.0, 0.03),
        H: (8, -4, 12), S0: (12, 0, -8), S1: (10, 0, -10), S2: (8, 0, -12), NK: (-12, 0, 6), HD: (-14, 0, 8),
        LA: (-58, 20, 0), LF: (-108, 12, 0), RA: (48, -24, 0), RF: (-35, -16, 0),
        LU: ( 40, 0, 0), LL: (58, 0, 0), LFT: ( 30, 0, 0),
        RU: (-52, 0, 0), RL: (28, 0, 0), RFT: (-10, 0, 0),
    }
    r_mid_r = {
        "hips_loc": (0.0, 0.0, -0.05),
        H: (10, 0, 0), S0: (12, 0, 0), S1: (10, 0, 0), S2: (8, 0, 0), NK: (-12, 0, 0), HD: (-14, 0, 0),
        LA: (6, 24, 0), LF: (-78, 16, 0), RA: (6, -24, 0), RF: (-78, -16, 0),
        LU: (-42, 0, 0), LL: (82, 0, 0), LFT: ( 12, 0, 0),
        RU: (-12, 0, 0), RL: (26, 0, 0), RFT: (-12, 0, 0),
    }
    actions.append(build_action(arm, "Run", [
        (1, r_stride_l), (6, r_mid_l), (11, r_stride_r), (16, r_mid_r), (21, r_stride_l),
    ], end_frame=20))

    actions.append(build_action(arm, "Spear_Run", [
        (1,  with_hip_spear(r_stride_l, -0.06,  0.03, -0.05)),
        (6,  with_hip_spear(r_mid_l,     0.00, -0.04, -0.09)),
        (11, with_hip_spear(r_stride_r,  0.06,  0.03, -0.05)),
        (16, with_hip_spear(r_mid_r,     0.00, -0.04, -0.09)),
        (21, with_hip_spear(r_stride_l, -0.06,  0.03, -0.05)),
    ], end_frame=20))

    # ------------------------------------------------------------------
    # 5. Jump (28f)
    # ------------------------------------------------------------------
    j_crouch = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.04, -0.24),
        H: (10, 0, 0), S0: (14, 0, 0), S1: (10, 0, 0), S2: (8, 0, 0), NK: (-18, 0, 0), HD: (-16, 0, 0),
        LA: (34, 24, 0), LF: (-15, 22, 0), RA: (34, -24, 0), RF: (-15, -22, 0),
        LU: (-46, 4, 0), LL: (82, 0, 0), LFT: (-34, 0, 0),
        RU: (-46, -4, 0), RL: (82, 0, 0), RFT: (-34, 0, 0),
    })
    j_launch = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, -0.04, 0.34),
        H: (-6, 0, 0), S0: (-4, 0, 0), S1: (-4, 0, 0), S2: (-4, 0, 0), NK: (4, 0, 0), HD: (6, 0, 0),
        LA: (-115, 6, 0), LF: (-125, -4, 0), RA: (-115, -6, 0), RF: (-125, 4, 0),
        LU: (12, 0, 0), LL: (24, 0, 0), LFT: (32, 0, 0),
        RU: (-10, 0, 0), RL: (36, 0, 0), RFT: (28, 0, 0),
    })
    j_apex = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, -0.02, 0.56),
        H: (4, 0, 0), S0: (8, 0, 0), S1: (6, 0, 0), S2: (4, 0, 0), NK: (-10, 0, 0), HD: (-10, 0, 0),
        LA: (-75, -18, 0), LF: (-105, -6, 0), RA: (-75, 18, 0), RF: (-105, 6, 0),
        LU: (-48, 4, 0), LL: (92, 0, 0), LFT: (12, 0, 0),
        RU: (-28, -4, 0), RL: (76, 0, 0), RFT: (18, 0, 0),
    })
    j_land = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.05, -0.26),
        H: (12, 0, 0), S0: (14, 0, 0), S1: (12, 0, 0), S2: (8, 0, 0), NK: (-16, 0, 0), HD: (-14, 0, 0),
        LA: (-44, 18, 0), LF: (-68, 12, 0), RA: (-44, -18, 0), RF: (-68, -12, 0),
        LU: (-52, 6, 0), LL: (90, 0, 0), LFT: (-36, 0, 0),
        RU: (-52, -6, 0), RL: (90, 0, 0), RFT: (-36, 0, 0),
    })
    actions.append(build_action(arm, "Jump", [
        (1, IDLE_BASE), (7, j_crouch), (11, j_launch), (16, j_apex), (22, j_land), (28, IDLE_BASE),
    ]))

    # ------------------------------------------------------------------
    # 6. Knife_Slash (22f): Snappy Far Cry Primal 1H diagonal slash!
    #    Blade (+Y) cleanly aligned perpendicular to slash arc via exact IK!
    # ------------------------------------------------------------------
    k_windup = compose_pose(IDLE_BASE, {
        "hips_loc": (0.03, 0.04, -0.04),
        H: (4, 0, -22), S0: (4, 0, -18), S1: (-2, 0, -24), S2: (-4, 0, -28), NK: (0, 0, 22), HD: (0, 0, 28),
        "ik_r": (Vector((-0.44, 0.08, 1.56)), Vector((-0.85, 0.35, -0.35)), Vector((-0.25, -0.78, 0.57)).normalized()),
        "ik_l": (Vector((0.26, -0.28, 1.15)), Vector((0.75, 0.35, -0.55))),
        LU: (-22, 4, 0), LL: (26, 0, 0), LFT: (-6, 0, 0),
        RU: ( 16,-4, 0), RL: (20, 0, 0), RFT: ( 6, 0, 0),
    })
    k_strike = compose_pose(IDLE_BASE, {
        "hips_loc": (-0.02, -0.08, -0.04),
        H: (8, 0, 14), S0: (12, 0, 16), S1: (12, 0, 20), S2: (10, 0, 24), NK: (-12, 0, -18), HD: (-14, 0, -24),
        "ik_r": (Vector((-0.02, -0.44, 1.18)), Vector((-0.65, 0.35, -0.65)), Vector((0.22, -0.97, 0.06)).normalized()),
        "ik_l": (Vector((0.36, 0.14, 1.05)), Vector((0.85, 0.40, -0.40))),
        LU: (-30, 4, 0), LL: (30, 0, 0), LFT: (-2, 0, 0),
        RU: ( 22,-4, 0), RL: (22, 0, 0), RFT: (12, 0, 0),
    })
    k_follow = compose_pose(IDLE_BASE, {
        "hips_loc": (-0.04, -0.10, -0.04),
        H: (10, 0, 28), S0: (14, 0, 26), S1: (14, 0, 30), S2: (12, 0, 34), NK: (-12, 0, -28), HD: (-14, 0, -34),
        "ik_r": (Vector((0.24, -0.34, 0.90)), Vector((-0.45, 0.45, -0.75)), Vector((0.68, -0.62, -0.38)).normalized()),
        "ik_l": (Vector((0.40, 0.20, 1.02)), Vector((0.85, 0.40, -0.40))),
        LU: (-34, 4, 0), LL: (34, 0, 0), LFT: (-2, 0, 0),
        RU: ( 24,-4, 0), RL: (26, 0, 0), RFT: (14, 0, 0),
    })
    actions.append(build_action(arm, "Knife_Slash", [
        (1,  IDLE_BASE),
        (5,  k_windup),   # Fast 0.13s anticipation (snappy game feel!)
        (8,  k_strike),   # Violent 3-frame diagonal sweep across center!
        (11, k_follow),   # Follow-through past center
        (13, k_follow),   # 2-frame hold for weight
        (22, IDLE_BASE),  # Crisp recovery
    ]))

    # ------------------------------------------------------------------
    # 7. Spear_Thrust (24f): TRUE TWO-HANDED OUTSIDE-HIP -> CENTERLINE STAB!
    #    - Shaft clears right hip/ribs (zero torso clipping!) while spear tip
    #      converges dead-center (x ~ 0.00) right onto the crosshair!
    #    - Both hands LOCKED onto the exact same shaft line!
    # ------------------------------------------------------------------
    THRUST_DIR = Vector((0.15, -0.988, 0.03)).normalized()

    sp_grab = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.02, 0.00, -0.04),
        H: (4, 0, -14), S0: (6, 0, -12), S1: (6, 0, -12), S2: (4, 0, -14),
        LS: (0, -6, 18),
        NK: (-4, 0, 14), HD: (-4, 0, 16),
        "ik_r": (Vector((-0.24, 0.00, 1.08)), Vector((-0.85, 0.45, -0.35)), THRUST_DIR),
        "ik_l_on_spear": (0.34, Vector((0.60, 0.25, -0.78))),
        LU: (-18, 4, 0), LL: (24, 0, 0), LFT: (-6, 0, 0),
        RU: ( 16,-4, 0), RL: (22, 0, 0), RFT: ( 4, 0, 0),
    })

    sp_coil = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.03, 0.06, -0.05),
        # Bladed stance coiled right for strong telegraph & zero torso clipping!
        H: (5, 0, -24), S0: (6, 0, -20), S1: (6, 0, -22), S2: (4, 0, -26),
        LS: (0, -8, 22),
        NK: (-4, 0, 24), HD: (-6, 0, 28),
        "ik_r": (Vector((-0.24, 0.14, 1.12)), Vector((-0.88, 0.40, -0.25)), THRUST_DIR),
        "ik_l_on_spear": (0.36, Vector((0.55, 0.25, -0.80))),
        LU: (-24, 4, 0), LL: (26, 0, 0), LFT: (-4, 0, 0),
        RU: ( 26,-4, 0), RL: (26, 0, 0), RFT: ( 8, 0, 0),
    })

    sp_strike = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.00, -0.14, -0.06),
        # Aggressive forward lunge; shoulders slightly bladed left/right so shaft clears right ribs!
        H: (10, 0, -8), S0: (14, 0, -6), S1: (14, 0, -6), S2: (12, 0, -6),
        LS: (0, -8, 24), RS: (0, 6, -10),
        NK: (-18, 0, 8), HD: (-20, 0, 10),
        # Rear hand outside right hip, front hand holding forward fulcrum, blade tip dead center!
        "ik_r": (Vector((-0.20, -0.18, 1.12)), Vector((-0.86, 0.35, -0.40)), THRUST_DIR),
        "ik_l_on_spear": (0.32, Vector((0.62, 0.25, -0.75))),
        LU: (-42, 4, 0), LL: (42, 0, 0), LFT: (-2, 0, 0),
        RU: ( 36,-4, 0), RL: (20, 0, 0), RFT: (22, 0, 0),
    })

    sp_pull = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.02, -0.02, -0.04),
        H: (6, 0, -14), S0: (8, 0, -12), S1: (6, 0, -12), S2: (4, 0, -14),
        LS: (0, -6, 18),
        NK: (-8, 0, 14), HD: (-8, 0, 16),
        "ik_r": (Vector((-0.24, 0.00, 1.08)), Vector((-0.85, 0.45, -0.35)), THRUST_DIR),
        "ik_l_on_spear": (0.34, Vector((0.60, 0.25, -0.78))),
        LU: (-20, 4, 0), LL: (26, 0, 0), LFT: (-6, 0, 0),
        RU: ( 14,-4, 0), RL: (22, 0, 0), RFT: ( 6, 0, 0),
    })

    actions.append(build_action(arm, "Spear_Thrust", [
        (1,  SPEAR_IDLE),  # Start from horizontal hip carry
        (4,  sp_grab),     # Left hand grabs shaft cleanly with both hands
        (8,  sp_coil),     # Bladed pull-back coil ("pool cue" lined straight down -Y)
        (12, sp_strike),   # Explosive 4-frame two-handed lunge thrust!
        (15, sp_strike),   # 3-frame hold for impact weight!
        (19, sp_pull),     # Pull back along straight line
        (24, SPEAR_IDLE),  # Smoothly return to hip-level horizontal carry!
    ]))

    # ------------------------------------------------------------------
    # 8. Spear_Throw (30f): Far Cry Primal overhead javelin aim -> whip release!
    # ------------------------------------------------------------------
    THROW_AIM_DIR = Vector((0.0, -0.95, 0.31)).normalized()   # ~18 deg up toward horizon!
    THROW_REL_DIR = Vector((0.0, -0.97, 0.24)).normalized()

    th_aim = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.04, 0.08, -0.04),
        H: (-4, 0, -34), S0: (-6, 0, -30), S1: (-8, 0, -36), S2: (-10, 0, -42),
        NK: (4, 0, 36), HD: (2, 0, 46),
        # Right hand cocked HIGH & BACK behind right ear, spear aimed dead forward-up!
        "ik_r": (Vector((-0.34, 0.26, 1.72)), Vector((-0.85, 0.20, -0.45)), THROW_AIM_DIR),
        # Left arm pointing straight forward at the target!
        "ik_l": (Vector((0.08, -0.52, 1.38)), Vector((0.70, 0.20, -0.65))),
        LU: (-24, 4, 0), LL: (24, 0, 0), LFT: (-2, 0, 0),
        RU: ( 30,-4, 0), RL: (30, 0, 0), RFT: ( 8, 0, 0),
    })

    th_release = compose_pose(SPEAR_IDLE, {
        "hips_loc": (0.00, -0.10, -0.05),
        H: (12, 0, 12), S0: (14, 0, 14), S1: (14, 0, 18), S2: (12, 0, 22),
        NK: (-16, 0, -18), HD: (-18, 0, -24),
        # Whip straight OVER right shoulder releasing along exact forward-up trajectory!
        "ik_r": (Vector((-0.14, -0.42, 1.62)), Vector((-0.75, 0.30, -0.55)), THROW_REL_DIR),
        "ik_l": (Vector((0.36, 0.14, 1.05)), Vector((0.85, 0.40, -0.40))),
        LU: (-38, 4, 0), LL: (34, 0, 0), LFT: (-2, 0, 0),
        RU: ( 34,-4, 0), RL: (26, 0, 0), RFT: (22, 0, 0),
    })

    th_follow = compose_pose(SPEAR_IDLE, {
        "hips_loc": (-0.03, -0.12, -0.06),
        H: (16, 0, 24), S0: (18, 0, 24), S1: (18, 0, 28), S2: (16, 0, 32),
        NK: (-20, 0, -28), HD: (-22, 0, -34),
        "ik_r": (Vector((0.20, -0.34, 1.00)), Vector((-0.55, 0.40, -0.70)), Vector((0.55, -0.72, -0.42)).normalized()),
        "ik_l": (Vector((0.40, 0.22, 1.02)), Vector((0.85, 0.40, -0.40))),
        LU: (-40, 4, 0), LL: (38, 0, 0), LFT: (-2, 0, 0),
        RU: ( 38,-4, 0), RL: (28, 0, 0), RFT: (26, 0, 0),
    })

    actions.append(build_action(arm, "Spear_Throw", [
        (1,  SPEAR_IDLE),
        (10, th_aim),
        (14, th_release),  # Explosive 4-frame whip release!
        (19, th_follow),
        (30, SPEAR_IDLE),
    ]))

    # ------------------------------------------------------------------
    # 9. Hit_React (18f): Sharp recoil stagger
    # ------------------------------------------------------------------
    hit_snap = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.14, -0.04),
        H: (-12, 0, -10), S0: (-16, 0, -12), S1: (-18, 0, -14), S2: (-16, 0, -16),
        NK: (-20, 0, 10), HD: (-24, 0, 16),
        LA: (-48, -18, -20), LF: (-78, -8, -18),
        RA: (-52,  18,  20), RF: (-82,  8,  18),
        LU: (-22, 4, 0), LL: (34, 0, 0), LFT: (-10, 0, 0),
        RU: ( 10,-4, 0), RL: (28, 0, 0), RFT: (  4, 0, 0),
    })
    hit_brace = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.08, -0.08),
        H: (8, 0, -4), S0: (12, 0, -4), S1: (10, 0, -4), S2: (8, 0, -6),
        NK: (-12, 0, 4), HD: (-12, 0, 6),
        LA: (-32, 22, 0), LF: (-62, 16, 0),
        RA: (-32, -22, 0), RF: (-62, -16, 0),
        LU: (-24, 4, 0), LL: (38, 0, 0), LFT: (-12, 0, 0),
        RU: (-10, -4, 0), RL: (30, 0, 0), RFT: (-10, 0, 0),
    })
    actions.append(build_action(arm, "Hit_React", [
        (1, IDLE_BASE), (5, hit_snap), (11, hit_brace), (18, IDLE_BASE),
    ]))

    # ------------------------------------------------------------------
    # 10. Death (40f): Dramatic collapse calibrated flush at Z = 0.0
    # ------------------------------------------------------------------
    d_stagger = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.12, -0.04),
        H: (-14, 0, -8), S0: (-18, 0, -8), S1: (-20, 0, -10), S2: (-18, 0, -12),
        NK: (-20, 0, 10), HD: (-24, 0, 16),
        LA: (-56, -12, -16), LF: (-80, -4, -10),
        RA: (-50,  14,  18), RF: (-74,  6,  14),
        LU: (-18, 4, 0), LL: (28, 0, 0), LFT: (-8, 0, 0),
        RU: ( 12,-4, 0), RL: (26, 0, 0), RFT: ( 6, 0, 0),
    })
    d_knees = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.16, -0.34),
        H: (-20, 0, 0), S0: (-14, 0, -4), S1: (-12, 0, -6), S2: (-10, 0, -6),
        NK: (-18, 0, 8), HD: (-22, 0, 12),
        LA: (-22, 22, 0), LF: (-35, 22, 0),
        RA: (-16, -24, 0), RF: (-28, -22, 0),
        LU: (-52, 6, 0), LL: (96, 0, 0), LFT: (22, 0, 0),
        RU: (-48, -6, 0), RL: (92, 0, 0), RFT: (20, 0, 0),
    })
    d_fall = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.25, -0.66),
        H: (-74, 0, 6), S0: (-78, 0, 8), S1: (-82, 0, 10), S2: (-84, 0, 12),
        NK: (-86, 0, 14), HD: (-84, 0, 22),
        LA: (-40, -18, 0), LF: (-60, -12, 0),
        RA: (-30,  22, 0), RF: (-50,  16, 0),
        LU: (-74,  10, 0), LL: (-66, 0, 0), LFT: (-30, 0, 0),
        RU: (-72, -10, 0), RL: (-68, 0, 0), RFT: (-34, 0, 0),
    })
    d_rest = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.30, -0.71),
        H: (-88, 0, 4), S0: (-89, 0, 6), S1: (-90, 0, 8), S2: (-90, 0, 10),
        NK: (-88, 0, 12), HD: (-86, 0, 20),
        LA: (-10, -28, -28), LF: (-6, -24, -18),
        RA: (-8,   30,  24), RF: (-4,  26,  16),
        LU: (-88,  10, 0), LL: (-86, 0, 0), LFT: (-38, 0, 0),
        RU: (-88, -12, 0), RL: (-82, 0, 0), RFT: (-32, 0, 0),
    })
    actions.append(build_action(arm, "Death", [
        (1, IDLE_BASE), (7, d_stagger), (16, d_knees), (27, d_fall), (33, d_rest), (40, d_rest),
    ]))

    # ------------------------------------------------------------------
    # 11. Swim_Idle (48f loop): Treading water (Far Cry Primal style)
    #     Upright chest with gentle sculling open hands & alternating kick
    # ------------------------------------------------------------------
    sw_i_base = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.0, -0.05),
        H: (10, 0, 0), S0: (8, 0, 0), S1: (6, 0, 0), S2: (4, 0, 0),
        NK: (-10, 0, 0), HD: (-12, 0, 0),
        "ik_r": (Vector((-0.44, -0.22, 1.04)), Vector((-0.80, 0.45, -0.40)), Vector((-0.55, -0.78, 0.25)).normalized()),
        "ik_l": (Vector(( 0.44, -0.22, 1.04)), Vector(( 0.80, 0.45, -0.40))),
        LU: (-22, 8, 0), LL: (48, 0, 0), LFT: (22, 0, 0),
        RU: ( 12,-8, 0), RL: (28, 0, 0), RFT: (16, 0, 0),
    })
    sw_i_in = compose_pose(sw_i_base, {
        "hips_loc": (0.0, -0.02, 0.01),
        H: (12, 0, -4), S0: (10, 0, 3), S1: (8, 0, 4), S2: (6, 0, 4),
        NK: (-12, 0, -3), HD: (-14, 0, -3),
        "ik_r": (Vector((-0.24, -0.38, 1.08)), Vector((-0.75, 0.35, -0.55)), Vector((-0.20, -0.96, 0.18)).normalized()),
        "ik_l": (Vector(( 0.24, -0.38, 1.08)), Vector(( 0.75, 0.35, -0.55))),
        LU: (  8, 6, 0), LL: (26, 0, 0), LFT: (24, 0, 0),
        RU: (-26,-6, 0), RL: (54, 0, 0), RFT: (18, 0, 0),
    })
    sw_i_out = compose_pose(sw_i_base, {
        "hips_loc": (0.0, 0.02, -0.09),
        H: (8, 0, 4), S0: (6, 0, -3), S1: (4, 0, -4), S2: (2, 0, -4),
        NK: (-8, 0, 3), HD: (-10, 0, 3),
        "ik_r": (Vector((-0.52, -0.10, 0.96)), Vector((-0.82, 0.42, -0.38)), Vector((-0.72, -0.64, -0.24)).normalized()),
        "ik_l": (Vector(( 0.52, -0.10, 0.96)), Vector(( 0.82, 0.42, -0.38))),
        LU: (-32, 10, 0), LL: (60, 0, 0), LFT: (28, 0, 0),
        RU: ( 16,-10, 0), RL: (24, 0, 0), RFT: (22, 0, 0),
    })
    sw_i_mid = compose_pose(sw_i_base, {
        "hips_loc": (0.0, 0.0, -0.02),
        H: (10, 0, 0), S0: (8, 0, 0), S1: (6, 0, 0), S2: (4, 0, 0),
        NK: (-10, 0, 0), HD: (-12, 0, 0),
        "ik_r": (Vector((-0.34, -0.30, 1.12)), Vector((-0.75, 0.45, -0.45)), Vector((-0.40, -0.88, 0.28)).normalized()),
        "ik_l": (Vector(( 0.34, -0.30, 1.12)), Vector(( 0.75, 0.45, -0.45))),
        LU: ( 14, 8, 0), LL: (30, 0, 0), LFT: (18, 0, 0),
        RU: (-18,-8, 0), RL: (46, 0, 0), RFT: (24, 0, 0),
    })
    actions.append(build_action(arm, "Swim_Idle", [
        (1, sw_i_base), (13, sw_i_in), (25, sw_i_out), (37, sw_i_mid), (49, sw_i_base),
    ], end_frame=48))

    # ------------------------------------------------------------------
    # 12. Swim_Forward (36f loop): Horizontal breaststroke scoop + kick
    #     Arms reach forward -> wide sweeping outward pull -> recover;
    #     Head stays lifted looking straight down -Y above the waterline!
    # ------------------------------------------------------------------
    sw_f_glide = {
        "hips_loc": (0.0, 0.06, -0.04),
        H: (58, 0, 0), S0: (62, 0, 0), S1: (64, 0, 0), S2: (62, 0, 0),
        NK: (22, 0, 0), HD: (6, 0, 0),
        "ik_r": (Vector((-0.16, -0.82, 1.24)), Vector((-0.72, 0.15, -0.68)), Vector((-0.06, -0.99, 0.08)).normalized()),
        "ik_l": (Vector(( 0.16, -0.82, 1.24)), Vector(( 0.72, 0.15, -0.68))),
        LU: (72, 4, 0), LL: (80, 0, 0), LFT: (108, 0, 0),
        RU: (72,-4, 0), RL: (80, 0, 0), RFT: (108, 0, 0),
    }
    sw_f_catch = {
        "hips_loc": (0.0, 0.02, -0.01),
        H: (54, 0, 0), S0: (58, 0, 0), S1: (60, 0, 0), S2: (58, 0, 0),
        NK: (18, 0, 0), HD: (4, 0, 0),
        "ik_r": (Vector((-0.54, -0.64, 1.12)), Vector((-0.88, 0.25, 0.40)), Vector((-0.68, -0.66, -0.32)).normalized()),
        "ik_l": (Vector(( 0.54, -0.64, 1.12)), Vector(( 0.88, 0.25, 0.40))),
        LU: (46, 18, 0), LL: (116, 0, 0), LFT: (78, 0, 0),
        RU: (46,-18, 0), RL: (116, 0, 0), RFT: (78, 0, 0),
    }
    sw_f_pull = {
        "hips_loc": (0.0, -0.04, 0.04),
        H: (50, 0, 0), S0: (54, 0, 0), S1: (56, 0, 0), S2: (54, 0, 0),
        NK: (14, 0, 0), HD: (0, 0, 0),
        "ik_r": (Vector((-0.46, -0.22, 0.94)), Vector((-0.80, 0.42, 0.42)), Vector((-0.55, 0.58, -0.60)).normalized()),
        "ik_l": (Vector(( 0.46, -0.22, 0.94)), Vector(( 0.80, 0.42, 0.42))),
        LU: (26, 24, 0), LL: (132, 0, 0), LFT: (56, 0, 0),
        RU: (26,-24, 0), RL: (132, 0, 0), RFT: (56, 0, 0),
    }
    sw_f_recover = {
        "hips_loc": (0.0, 0.02, -0.02),
        H: (60, 0, 0), S0: (64, 0, 0), S1: (66, 0, 0), S2: (64, 0, 0),
        NK: (24, 0, 0), HD: (8, 0, 0),
        "ik_r": (Vector((-0.18, -0.58, 1.06)), Vector((-0.68, 0.35, -0.64)), Vector((-0.12, -0.96, 0.24)).normalized()),
        "ik_l": (Vector(( 0.18, -0.58, 1.06)), Vector(( 0.68, 0.35, -0.64))),
        LU: (66, 10, 0), LL: (96, 0, 0), LFT: (116, 0, 0),
        RU: (66,-10, 0), RL: (96, 0, 0), RFT: (116, 0, 0),
    }
    actions.append(build_action(arm, "Swim_Forward", [
        (1, sw_f_glide), (10, sw_f_catch), (19, sw_f_pull), (28, sw_f_recover), (37, sw_f_glide),
    ], end_frame=36))

    # ------------------------------------------------------------------
    # 13. Skinning (48f loop): Kneeling Far Cry Primal carcass carving!
    #     Left hand braces hide low in front; Right hand draws knife in
    #     3 crisp carving slices across the carcass!
    # ------------------------------------------------------------------
    sk_base = compose_pose(IDLE_BASE, {
        "hips_loc": (0.0, 0.06, -0.34),
        H: (26, 0, 0), S0: (24, 0, 0), S1: (22, 0, 0), S2: (18, 0, 0),
        NK: (-10, 0, 0), HD: (-6, 0, 0),
        "ik_l": (Vector(( 0.16, -0.44, 0.44)), Vector(( 0.80, 0.25, 0.55))),
        "ik_r": (Vector((-0.26, -0.38, 0.62)), Vector((-0.82, 0.25, 0.48)), Vector((0.36, -0.82, -0.44)).normalized()),
        LU: (-74, 8, 0), LL: (116, 0, 0), LFT: (32, 0, 0),
        RU: (-48, -8, 0), RL: (106, 0, 0), RFT: (40, 0, 0),
    })
    sk_slice_a = compose_pose(sk_base, {
        "hips_loc": (0.0, 0.02, -0.36),
        S1: (26, 0, 8), S2: (24, 0, 10), HD: (-4, 0, -6),
        "ik_l": (Vector(( 0.15, -0.46, 0.42)), Vector(( 0.80, 0.25, 0.55))),
        "ik_r": (Vector(( 0.02, -0.52, 0.44)), Vector((-0.78, 0.30, 0.55)), Vector((0.64, -0.66, -0.39)).normalized()),
    })
    sk_lift = compose_pose(sk_base, {
        "hips_loc": (0.0, 0.08, -0.32),
        S1: (18, 0, -6), S2: (16, 0, -8), HD: (-8, 0, 4),
        "ik_l": (Vector(( 0.17, -0.44, 0.45)), Vector(( 0.80, 0.25, 0.55))),
        "ik_r": (Vector((-0.30, -0.34, 0.70)), Vector((-0.85, 0.20, 0.48)), Vector((0.28, -0.78, -0.56)).normalized()),
    })
    sk_slice_b = compose_pose(sk_base, {
        "hips_loc": (0.0, 0.01, -0.37),
        S1: (28, 0, 10), S2: (26, 0, 12), HD: (-4, 0, -8),
        "ik_l": (Vector(( 0.14, -0.46, 0.42)), Vector(( 0.80, 0.25, 0.55))),
        "ik_r": (Vector(( 0.05, -0.50, 0.43)), Vector((-0.75, 0.35, 0.55)), Vector((0.52, -0.74, -0.42)).normalized()),
    })
    actions.append(build_action(arm, "Skinning", [
        (1, sk_base), (9, sk_slice_a), (18, sk_lift), (28, sk_slice_b), (38, sk_lift), (49, sk_base),
    ], end_frame=48))

    return actions


def auto_ground_death_pose(arm, mesh_obj, death_act):
    arm.animation_data.action = death_act
    bpy.context.scene.frame_set(35)
    min_z = get_mesh_world_min_z(mesh_obj)
    if abs(min_z) > 0.015:
        hips_pb = arm.pose.bones[H]
        arm_mw3 = arm.matrix_world.to_3x3().normalized()
        b_rest_world = arm_mw3 @ hips_pb.bone.matrix_local.to_3x3().normalized()
        local_delta = b_rest_world.inverted() @ Vector((0.0, 0.0, -min_z))
        for fc in get_action_fcurves(death_act):
            if fc.data_path == f'pose.bones["{H}"].location':
                comp_delta = local_delta[fc.array_index]
                for kp in fc.keyframe_points:
                    if kp.co.x >= 26:
                        kp.co.y += comp_delta
                fc.update()
        bpy.context.scene.frame_set(35)
        print(f"Death frame 35 calibrated min_z = {get_mesh_world_min_z(mesh_obj):.3f}")


def attach_weapon_exact(arm, glb_path, obj_name, bone_name):
    """
    Mount weapon GLB on bone_name with EXACT SAME ZERO-ROTATION ALIGNMENT as Godot's
    BoneAttachment3D(mixamorig_RightHand)!
    Wait: Blender's parent_type='BONE' attaches at the bone TAIL with +Y along bone.
    So we offset -bone_length along local Y (head of bone!) and ZERO rotation (blade = +Y)!
    """
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    added = [o for o in bpy.data.objects if o not in before]
    w_obj = next((o for o in added if o.type == 'MESH'), None)
    if w_obj is None:
        return None
    w_obj.name = obj_name
    for m in w_obj.data.materials:
        if m and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == 'TEX_IMAGE':
                    n.interpolation = 'Closest'

    # Remember glTF importer brings Blender +Z blade -> Blender +Z directly (glTF Y-up -> Z-up)!
    # So inside bone local space (where bone axis is +Y), rotate +90 deg X so mesh +Z aligns with bone +Y!
    # Wait: verify with exact matrix print!
    bone_len = arm.data.bones[bone_name].length
    w_obj.parent = arm
    w_obj.parent_type = 'BONE'
    w_obj.parent_bone = bone_name
    w_obj.rotation_mode = 'XYZ'  # Critical! glTF importer defaults to QUATERNION!
    # Place grip origin cleanly inside the rounded ball hand (~0.06m past wrist)
    w_obj.location = Vector((0.0, -bone_len + 0.06, 0.0))
    # Rotate mesh +Z (blade!) onto bone +Y (exact same mapping as Godot BoneAttachment3D with rot=(0,0,0)!)
    w_obj.rotation_euler = Euler((math.radians(-90.0), 0.0, 0.0), 'XYZ')
    bpy.context.view_layer.update()
    # Sanity check alignment dot product against RightHand world +Y
    zs = [v.co.z for v in w_obj.data.vertices]
    tip_w = w_obj.matrix_world @ Vector((0.0, 0.0, max(zs)))
    base_w = w_obj.matrix_world @ Vector((0.0, 0.0, min(zs)))
    w_dir = (tip_w - base_w).normalized()
    pb = arm.pose.bones[bone_name]
    b_dir = ((arm.matrix_world @ pb.tail) - (arm.matrix_world @ pb.head)).normalized()
    print(f"Weapon {obj_name} aligned dot(blade, bone+Y) = {w_dir.dot(b_dir):+.4f}")
    return w_obj


def stitch_contact_sheet(image_paths, out_path, cols=3, cell_w=420, cell_h=340):
    rows = math.ceil(len(image_paths) / cols)
    W, H = cols * cell_w, rows * cell_h
    canvas = [0.12] * (W * H * 4)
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
            src_row = y * iw * 4
            dst_row = ((oy + y) * W + ox) * 4
            canvas[dst_row:dst_row + min(iw, cell_w) * 4] = px[src_row:src_row + min(iw, cell_w) * 4]
        bpy.data.images.remove(img)
    out_img = bpy.data.images.new("Sheet", width=W, height=H, alpha=False)
    out_img.pixels.foreach_set(canvas)
    out_img.filepath_raw = out_path
    out_img.file_format = 'PNG'
    out_img.save()
    bpy.data.images.remove(out_img)


def measure_hand_spear_alignment(arm, act, frame_list):
    """Print exact RightHand world +Y direction & distance from LeftHand to spear line!"""
    arm.animation_data.action = act
    print(f"--- Align check: {act.name} ---")
    for f in frame_list:
        bpy.context.scene.frame_set(f)
        bpy.context.view_layer.update()
        rh = arm.pose.bones[RH]
        lh = arm.pose.bones[LH]
        rh_w = arm.matrix_world @ rh.head
        lh_w = arm.matrix_world @ lh.head
        spear_dir = ((arm.matrix_world @ rh.tail) - rh_w).normalized()
        v = lh_w - rh_w
        along = v.dot(spear_dir)
        perp = (v - spear_dir * along).length
        print(f"  f={f:2d}: spear_dir=({spear_dir.x:+.3f},{spear_dir.y:+.3f},{spear_dir.z:+.3f}) | LH_along={along:+.3f}m perp_err={perp:.4f}m")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30

    bpy.ops.import_scene.fbx(filepath=INPUT_FBX)
    arm = bpy.data.objects["Armature"]
    mesh_obj = bpy.data.objects["Player_Caveman"]
    restore_ps1_materials(mesh_obj)

    built = make_all_animations(arm)
    act_map = {act.name: act for act, _ in built}
    auto_ground_death_pose(arm, mesh_obj, act_map["Death"])

    # Push every Action onto its own named NLA track for Godot glTF 2.0 export
    arm.animation_data.action = None
    for act, (f0, f1) in built:
        track = arm.animation_data.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, int(f0), act)
        strip.action_frame_start = f0
        strip.action_frame_end = f1
        strip.name = act.name
        track.mute = False

    print(f"=== BUILT {len(built)} ACTIONS (30 FPS) ===")
    for act, (f0, f1) in built:
        print(f"  {act.name:14s}: frames {f0}..{f1} ({(f1 - f0) / 30.0:.2f}s)")

    # Export clean animated Godot .glb (ONLY Armature + Player_Caveman!)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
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
    print(f"Exported animated GLB -> {GLB_OUT} ({os.path.getsize(GLB_OUT)} bytes)")

    # Save .blend cleanly
    arm.animation_data.action = act_map["Spear_Idle"]
    scene.frame_start = 1
    scene.frame_end = 60
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)

    # Verify exact mathematical spear alignment with NLA muted
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    measure_hand_spear_alignment(arm, act_map["Spear_Idle"], [1, 16, 46])
    measure_hand_spear_alignment(arm, act_map["Spear_Thrust"], [1, 4, 8, 12, 15, 19, 24])
    measure_hand_spear_alignment(arm, act_map["Spear_Throw"], [1, 10, 14])

    # Mount weapons using EXACT Godot-matching +Y-along-bone orientation!
    knife = attach_weapon_exact(arm, KNIFE_GLB, "Prev_Knife", RH)
    spear = attach_weapon_exact(arm, SPEAR_GLB, "Prev_Spear", RH)

    # Studio floor & lighting
    bm_g = bmesh.new()
    bmesh.ops.create_grid(bm_g, x_segments=1, y_segments=1, size=10.0)
    mg = bpy.data.meshes.new("Prev_Floor"); bm_g.to_mesh(mg); bm_g.free()
    floor = bpy.data.objects.new("Prev_Floor", mg)
    scene.collection.objects.link(floor)
    mf = bpy.data.materials.new("Prev_Floor_Mat"); mf.use_nodes = True
    mf.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.16, 0.12, 1.0)
    mf.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.96
    floor.data.materials.append(mf)

    world = bpy.data.worlds.new("PrevWorld"); scene.world = world; world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.34, 0.42, 0.46, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85

    sun_d = bpy.data.lights.new("Sun", type='SUN'); sun_d.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_d); scene.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(52), math.radians(15), math.radians(-38)), 'XYZ')

    cam_d = bpy.data.cameras.new("PrevCam"); cam_d.lens = 36.0
    cam = bpy.data.objects.new("PrevCam", cam_d); scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.filter_size = 0.01
    scene.render.resolution_x = 420
    scene.render.resolution_y = 340

    def render_shots(shots, out_path, cols):
        tmps = []
        for idx, (aname, frame, cloc, ctgt, sk, ss) in enumerate(shots):
            arm.animation_data.action = act_map[aname]
            scene.frame_set(frame)
            if knife: knife.hide_render = not sk
            if spear: spear.hide_render = not ss
            cam.location = Vector(cloc)
            cam.rotation_euler = (Vector(ctgt) - cam.location).to_track_quat('-Z', 'Y').to_euler()
            p = os.path.join(RENDER_DIR, f"_tmp_{idx}_{aname}.png")
            scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            tmps.append(p)
        stitch_contact_sheet(tmps, out_path, cols=cols, cell_w=420, cell_h=340)
        for p in tmps:
            try:
                os.remove(p)
            except OSError:
                pass

    # Dedicated 2x3 CLOSE-UP SHEET for Spear hip-carry & 2-handed thrust verification!
    spear_shots = [
        ("Spear_Idle",    1, (-2.8, -1.8, 1.15), (0.0, -0.35, 0.96), False, True),  # Side view hip carry
        ("Spear_Idle",    1, (-0.4, -3.5, 1.25), (0.0, -0.10, 1.00), False, True),  # Front view hip carry
        ("Spear_Walk",    9, (-2.9, -1.8, 1.15), (0.0, -0.35, 0.96), False, True),  # Walking hip carry
        ("Spear_Thrust",  8, (-2.8, -1.7, 1.25), (0.0, -0.10, 1.08), False, True),  # 2H Coil pull-back!
        ("Spear_Thrust", 12, (-3.1, -1.7, 1.25), (0.0, -0.45, 1.08), False, True),  # 2H Full straight thrust (side)!
        ("Spear_Thrust", 12, (-0.6, -3.6, 1.55), (0.0, -0.40, 1.05), False, True),  # 2H Full straight thrust (front)!
    ]
    render_shots(spear_shots, SHEET_SPEAR_OUT, cols=3)

    # Full 3x4 overview of ALL 12 animations
    all_shots = [
        ("Idle",         16, (-1.8, -3.4, 1.25), (0.0,  0.0, 0.98), False, False),
        ("Walk",          1, (-3.1, -1.9, 1.20), (0.0,  0.0, 0.95), False, False),
        ("Run",           1, (-3.2, -1.7, 1.25), (0.0,  0.0, 0.95), False, False),
        ("Jump",         16, (-3.0, -2.8, 1.65), (0.0,  0.0, 1.40), False, False),
        ("Spear_Idle",    1, (-2.8, -2.1, 1.20), (0.0, -0.3, 0.98), False, True),
        ("Spear_Walk",    1, (-3.0, -1.9, 1.20), (0.0, -0.3, 0.98), False, True),
        ("Spear_Run",     1, (-3.2, -1.7, 1.20), (0.0, -0.3, 0.98), False, True),
        ("Knife_Slash",   8, (-2.0, -3.1, 1.35), (0.0, -0.2, 1.05), True,  False),
        ("Spear_Thrust", 12, (-3.2, -2.0, 1.28), (0.0, -0.4, 1.05), False, True),
        ("Spear_Throw",  10, (-3.0, -2.5, 1.45), (0.0,  0.0, 1.20), False, True),
        ("Hit_React",     5, (-2.4, -3.0, 1.30), (0.0,  0.05,1.00), False, False),
        ("Death",        35, (-2.8, -2.8, 1.80), (0.0,  0.45,0.25), False, False),
    ]
    render_shots(all_shots, SHEET_ALL_OUT, cols=4)

    # Dedicated 2x3 sheet for Swim_Idle & Swim_Forward verification!
    SHEET_SWIM_OUT = os.path.join(RENDER_DIR, "preview_swim_anims.png")
    swim_shots = [
        ("Swim_Idle",     1, (-2.8, -1.6, 1.35), (0.0,  0.0, 0.90), False, False),
        ("Swim_Idle",    13, (-0.5, -3.3, 1.30), (0.0,  0.0, 0.96), False, False),
        ("Swim_Forward",  1, (-3.1, -1.3, 1.35), (0.0, -0.25, 1.00), False, False),
        ("Swim_Forward", 10, (-0.4, -3.5, 1.45), (0.0, -0.25, 1.05), False, False),
        ("Swim_Forward", 19, (-3.1, -1.3, 1.35), (0.0, -0.15, 0.98), False, False),
        ("Swim_Forward", 28, (-2.9, -2.1, 1.45), (0.0, -0.20, 1.00), False, False),
    ]
    render_shots(swim_shots, SHEET_SWIM_OUT, cols=3)

    print("DONE! Saved:", SHEET_SPEAR_OUT, SHEET_ALL_OUT, "and", SHEET_SWIM_OUT)


if __name__ == "__main__":
    main()
