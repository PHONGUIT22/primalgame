import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL KARGOR — CUSTOM TRAILER STORY ANIMATIONS (6 ACTIONS, 30 FPS)
# Reuses exact 25-bone Mixamo rig & analytical 2-bone IK from animate_caveman.py
# Output:
#   - demo_godot/assets/characters/trailer_story_anims.glb
#   - renders/preview_trailer_anims.png (2x3 visual contact sheet)
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
sys.path.insert(0, os.path.join(BASE_DIR, "scripts"))
import animate_caveman as ac

H, S0, S1, S2, NK, HD = ac.H, ac.S0, ac.S1, ac.S2, ac.NK, ac.HD
LS, LA, LF, LH = ac.LS, ac.LA, ac.LF, ac.LH
RS, RA, RF, RH = ac.RS, ac.RA, ac.RF, ac.RH
LU, LL, LFT, LT = ac.LU, ac.LL, ac.LFT, ac.LT
RU, RL, RFT, RT = ac.RU, ac.RL, ac.RFT, ac.RT

OUT_GLB = os.path.join(BASE_DIR, "demo_godot", "assets", "characters", "trailer_story_anims.glb")
OUT_SHEET = os.path.join(BASE_DIR, "renders", "preview_trailer_anims.png")
MAT_GLB = os.path.join(BASE_DIR, "demo_godot", "assets", "props", "prop_sleeping_mat.glb")
CLUB_GLB = os.path.join(BASE_DIR, "demo_godot", "assets", "weapons", "weapon_heavy_club.glb")


def solve_leg_pose(arm, pose_dict, side_left, ankle_tgt, pole_dir, foot_dir):
    """Computes exact world-Euler (rx, ry, rz) for UpperLeg, LowerLeg, Foot, Toe
    using 2-bone IK so crossed legs hit exact 3D world targets without guesswork."""
    arm_mw = arm.matrix_world
    arm_mw3 = arm_mw.to_3x3().normalized()

    def rhead(bn):
        return arm_mw @ arm.data.bones[bn].head_local

    # Compute posed Hips world position & rotation
    dx, dy, dz = pose_dict.get("hips_loc", (0.0, 0.0, 0.0))
    hips_pos = rhead(H) + Vector((dx, dy, dz))
    h_rest = arm_mw3 @ arm.data.bones[H].matrix_local.to_3x3().normalized()
    hx, hy, hz = pose_dict.get(H, (0.0, 0.0, 0.0))
    hips_rot = ac.w_euler(hx, hy, hz) @ h_rest

    u_bn, l_bn, f_bn, t_bn = (LU, LL, LFT, LT) if side_left else (RU, RL, RFT, RT)
    # World hip-joint position after Hips transform
    off_local = arm.data.bones[H].matrix_local.to_3x3().inverted() @ (
        arm.data.bones[u_bn].head_local - arm.data.bones[H].head_local
    )
    hip_j = hips_pos + (hips_rot @ off_local)
    l1 = (rhead(l_bn) - rhead(u_bn)).length
    l2 = (rhead(f_bn) - rhead(l_bn)).length
    knee_pos, foot_pos = ac.solve_2bone_ik(hip_j, Vector(ankle_tgt), Vector(pole_dir), l1, l2)

    out = {}
    # Upper leg
    u_rest = arm_mw3 @ arm.data.bones[u_bn].matrix_local.to_3x3().normalized()
    u_dir = (rhead(l_bn) - rhead(u_bn)).normalized()
    u_rot = ac.swing_align_matrix(u_dir, knee_pos - hip_j) @ u_rest
    u_delta = (u_rot @ u_rest.inverted()).to_euler('XYZ')
    out[u_bn] = tuple(math.degrees(a) for a in u_delta)

    # Lower leg
    l_rest = arm_mw3 @ arm.data.bones[l_bn].matrix_local.to_3x3().normalized()
    l_dir = (rhead(f_bn) - rhead(l_bn)).normalized()
    l_rot = ac.swing_align_matrix(l_dir, foot_pos - knee_pos) @ l_rest
    l_delta = (l_rot @ l_rest.inverted()).to_euler('XYZ')
    out[l_bn] = tuple(math.degrees(a) for a in l_delta)

    # Foot & Toe
    f_rest = arm_mw3 @ arm.data.bones[f_bn].matrix_local.to_3x3().normalized()
    f_dir = (rhead(t_bn) - rhead(f_bn)).normalized()
    f_rot = ac.swing_align_matrix(f_dir, Vector(foot_dir)) @ f_rest
    f_delta = (f_rot @ f_rest.inverted()).to_euler('XYZ')
    out[f_bn] = tuple(math.degrees(a) for a in f_delta)
    out[t_bn] = out[f_bn]
    return out, knee_pos, foot_pos


def make_trailer_actions(arm):
    built = []

    # 1. Sleep_CrossLegged (60f loop = 2.0s):
    #    Lying flat on back on sleeping mat, BOTH hands clasped behind head with elbows splayed out,
    #    LEFT leg bent up with foot planted flat on mat, RIGHT leg draped/crossed directly OVER the
    #    raised left knee with right foot dangling lazily & wagging in the air!
    sleep_base = {
        "hips_loc": (0.0, 0.0, -0.74),
        H:   (-88, 0, 0),
        S0:  (-85, 0, 0),
        S1:  (-80, 0, 0),
        S2:  (-74, 0, 0),
        NK:  (-58, 0, 0),
        HD:  (-46, 0, 0),
        LS:  (-70, 0, 0),
        RS:  (-70, 0, 0),
        # Hands tucked cleanly under/behind skull with elbows flared wide outward on the mat!
        "ik_l": (( 0.08, 0.62, 0.21), ( 0.96, 0.05, 0.22)),
        "ik_r": ((-0.08, 0.62, 0.21), (-0.96, 0.05, 0.22), (0.95, 0.0, 0.15)),
    }
    # Left leg planted flat on mat (knee stands cleanly up at z~0.41, heel planted close & flush on mat!)
    l_leg, l_knee, _ = solve_leg_pose(
        arm, sleep_base, True,
        ankle_tgt=(0.11, -0.45, 0.08),
        pole_dir=(0.02, 0.0, 1.0),
        foot_dir=(0.0, -0.96, -0.22),
    )
    sleep_base.update(l_leg)

    # Right leg CROSSED DIRECTLY ON TOP OF LEFT KNEE with NATURAL BENT KNEE (~108-126 deg, NEVER straight!):
    # Right knee perches directly above L_knee (z > L_knee.z) with solid visual contact;
    # right shin & foot droop casually forward-down and gently bob up/down!
    r_leg_lo, r_knee_lo, r_foot_lo = solve_leg_pose(
        arm, sleep_base, False,
        ankle_tgt=(l_knee.x + 0.11, l_knee.y - 0.16, l_knee.z - 0.15),
        pole_dir=(0.06, 0.02, 1.0),
        foot_dir=(0.14, -0.78, -0.60),
    )
    sleep_base.update(r_leg_lo)
    # Measure actual right knee bend angle to confirm natural ~105-128 deg (not straight 175 deg!)
    r_hip_approx = Vector((-0.10, 0.0, 0.16))
    v_th = (r_hip_approx - r_knee_lo).normalized()
    v_sh = (r_foot_lo - r_knee_lo).normalized()
    ang_lo = math.degrees(math.acos(max(-1.0, min(1.0, v_th.dot(v_sh)))))

    sleep_mid = ac.compose_pose(sleep_base, {
        S2:  (-72, 0, 0),
        HD:  (-44, 0, 5),
    })
    # Subtle relaxed foot bob (knee stays comfortably bent ~122 deg, perched squarely ON TOP of left knee!)
    r_leg_hi, r_knee_hi, r_foot_hi = solve_leg_pose(
        arm, sleep_mid, False,
        ankle_tgt=(l_knee.x + 0.13, l_knee.y - 0.21, l_knee.z - 0.05),
        pole_dir=(0.06, 0.02, 1.0),
        foot_dir=(0.14, -0.92, -0.25),
    )
    sleep_mid.update(r_leg_hi)
    ang_hi = math.degrees(math.acos(max(-1.0, min(1.0, (r_hip_approx - r_knee_hi).normalized().dot((r_foot_hi - r_knee_hi).normalized())))))
    print(f"Sleep_CrossLegged IK: L_knee={tuple(round(v,3) for v in l_knee)}, R_knee_lo={tuple(round(v,3) for v in r_knee_lo)} ({ang_lo:.1f}deg), R_knee_hi={tuple(round(v,3) for v in r_knee_hi)} ({ang_hi:.1f}deg)")
    built.append(ac.build_action(arm, "Sleep_CrossLegged", [
        (1, sleep_base), (16, sleep_mid), (31, sleep_base), (46, sleep_mid), (61, sleep_base),
    ]))

    # 2. Wake_Furious (36f = 1.2s):
    #    Lying -> annoyed sit-up -> jump onto feet gripping Stone Knife ready to kill!
    sit_up = {
        "hips_loc": (0.0, -0.05, -0.64),
        H:   (-20, 0, 0),
        S0:  (-10, 0, 0),
        S1:  ( -2, 0, 0),
        S2:  (  8, 0, 0),
        NK:  ( 14, 0, 0),
        HD:  ( 18, 0, 0),
        "ik_l": (( 0.32, 0.12, 0.14), ( 0.75, 0.40, 0.45)),
        "ik_r": ((-0.28, 0.10, 0.16), (-0.75, 0.40, 0.45), (0.0, -0.8, 0.5)),
        LU:  (-112,  6,  8),
        LL:  ( -16,  6,  8),
        LFT: ( -82,  6,  8),
        RU:  (-108, -6, -8),
        RL:  ( -14, -6, -8),
        RFT: ( -82, -6, -8),
    }
    push_rise = {
        "hips_loc": (0.0, -0.14, -0.34),
        H:   (18, 0, -4),
        S0:  (24, 0, -2),
        S1:  (26, 0,  0),
        S2:  (24, 0,  0),
        NK:  (10, 0,  0),
        HD:  ( 2, 0,  0),
        "ik_l": (( 0.28, -0.26, 0.72), ( 0.65, 0.45, 0.20)),
        "ik_r": ((-0.28, -0.18, 0.76), (-0.65, 0.45, 0.20), (-0.1, -0.9, 0.3)),
        LU:  (-56,  4,  4),
        LL:  ( 36,  4,  4),
        LFT: (  6,  4,  4),
        RU:  (-46, -4, -4),
        RL:  ( 42, -4, -4),
        RFT: ( 10, -4, -4),
    }
    furious_stand = {
        "hips_loc": (0.0, -0.18, 0.0),
        H:   ( 8, 0, -14),
        S0:  (12, 0, -16),
        S1:  (14, 0, -18),
        S2:  (16, 0, -20),
        NK:  ( 6, 0,  -4),
        HD:  ( 4, 0,   2),
        "ik_l": (( 0.24, -0.34, 1.08), ( 0.60, 0.40, -0.45)),
        "ik_r": ((-0.32, -0.18, 1.06), (-0.70, 0.55, -0.35), (0.05, -0.96, 0.24)),
        LU:  (-18,  4,  6),
        LL:  ( 14,  4,  6),
        LFT: (  0,  4,  6),
        RU:  ( 16, -4, -14),
        RL:  ( 22, -4, -14),
        RFT: (  6, -4, -14),
    }
    built.append(ac.build_action(arm, "Wake_Furious", [
        (1, sleep_base), (11, sit_up), (23, push_rise), (36, furious_stand),
    ]))

    # 3. Scold_Yell (48f loop = 1.6s):
    #    Furious tribesman leaning forward pointing & jabbing downward scolding the sleeper!
    scold_a = {
        "hips_loc": (0.0, -0.04, -0.04),
        H:   (12, 0, -6),
        S0:  (20, 0, -6),
        S1:  (26, 0, -4),
        S2:  (30, 0,  2),
        NK:  (22, 0,  0),
        HD:  (30, -6, 8),
        "ik_l": (( 0.30,  0.02, 0.94), ( 0.95, 0.25, -0.15)),
        "ik_r": ((-0.12, -0.58, 1.18), (-0.70, 0.15, -0.60), (0.05, -0.90, -0.40)),
        LU:  (-12, 3, 6),
        LL:  ( 10, 3, 6),
        LFT: (  0, 3, 6),
        RU:  ( 10, -3, -8),
        RL:  ( 14, -3, -8),
        RFT: (  2, -3, -8),
    }
    scold_jab = ac.compose_pose(scold_a, {
        "hips_loc": (0.0, -0.11, -0.08),
        S2:  (38, 0, 14),
        HD:  (38, 8, -10),
        "ik_r": ((-0.02, -0.78, 0.88), (-0.55, 0.10, -0.75), (0.08, -0.78, -0.62)),
        RU:  (-22, -4, -6),
        RL:  ( 28, -4, -6),
    })
    scold_stomp = ac.compose_pose(scold_a, {
        "hips_loc": (0.0, -0.06, -0.03),
        S2:  (24, 0, -10),
        HD:  (24, -10, 12),
        "ik_r": ((-0.22, -0.46, 1.38), (-0.75, 0.25, -0.35), (0.0, -0.88, -0.45)),
        RU:  (-32, -4, -4),
        RL:  ( 48, -4, -4),
    })
    built.append(ac.build_action(arm, "Scold_Yell", [
        (1, scold_a), (10, scold_jab), (19, scold_a), (28, scold_stomp), (38, scold_jab), (49, scold_a),
    ]))

    # 4. Knife_Murder_Stab (30f = 1.0s):
    #    Vicious coiled wind-up -> explosive deep chest lunge stab -> hold -> rip out!
    stab_coil = {
        "hips_loc": (0.0, 0.06, -0.06),
        H:   (10, 0, -28),
        S0:  (14, 0, -34),
        S1:  (16, 0, -38),
        S2:  (18, 0, -42),
        NK:  ( 8, 0, -14),
        HD:  ( 4, 0,   4),
        "ik_l": (( 0.16, -0.42, 1.18), ( 0.65, 0.20, -0.55)),
        "ik_r": ((-0.36,  0.14, 1.14), (-0.75, 0.60, -0.25), (0.08, -0.98, 0.10)),
        LU:  (-22, 4,  8),
        LL:  ( 18, 4,  8),
        LFT: (  2, 4,  8),
        RU:  ( 22, -4, -22),
        RL:  ( 28, -4, -22),
        RFT: (  8, -4, -22),
    }
    stab_impact = {
        "hips_loc": (0.0, -0.38, -0.10),
        H:   (18, 0,  18),
        S0:  (24, 0,  22),
        S1:  (28, 0,  26),
        S2:  (30, 0,  28),
        NK:  (12, 0,   6),
        HD:  ( 4, 0,  -4),
        "ik_l": (( 0.34,  0.04, 1.02), ( 0.80, 0.50, -0.30)),
        "ik_r": ((-0.04, -0.84, 1.18), (-0.50, 0.15, -0.75), (0.02, -0.99, 0.06)),
        LU:  (-42, 4,  6),
        LL:  ( 32, 4,  6),
        LFT: (  6, 4,  6),
        RU:  ( 36, -4, -6),
        RL:  ( 24, -4, -6),
        RFT: ( 16, -4, -6),
    }
    built.append(ac.build_action(arm, "Knife_Murder_Stab", [
        (1, furious_stand), (7, stab_coil), (12, stab_impact), (20, stab_impact), (30, furious_stand),
    ], interpolation='LINEAR'))

    # 5. Chief_Command_Exile (72f = 2.4s):
    #    Warlord Kravn (1200 HP) glaring down at dead tribesman -> towering arm point toward the mountain!
    chief_glare = {
        "hips_loc": (0.0, 0.0, -0.02),
        H:   ( 6, 0, -8),
        S0:  (10, 0, -8),
        S1:  (14, 0, -6),
        S2:  (16, 0, -4),
        NK:  (18, 0,  0),
        HD:  (28, 0,  0),
        "ik_l": (( 0.34, -0.14, 0.96), ( 0.80, 0.35, -0.40)),
        "ik_r": ((-0.36, -0.16, 0.92), (-0.75, 0.45, -0.35), (0.05, -0.65, -0.75)),
        LU:  (-8, 4,  6),
        LL:  ( 8, 4,  6),
        LFT: ( 0, 4,  6),
        RU:  ( 8, -4, -10),
        RL:  ( 8, -4, -10),
        RFT: ( 0, -4, -10),
    }
    chief_point = {
        "hips_loc": (0.0, -0.02, 0.0),
        H:   (-2, 0,  14),
        S0:  (-4, 0,  16),
        S1:  (-6, 0,  18),
        S2:  (-8, 0,  22),
        NK:  (-6, 0,   6),
        HD:  (-8, 0,  -4),
        # Massive commanding left arm raised & pointing ruthlessly toward the mountain peak!
        "ik_l": (( 0.14, -0.82, 1.66), ( 0.58, 0.05, -0.78)),
        "ik_r": ((-0.40, -0.10, 0.94), (-0.80, 0.45, -0.30), (0.08, -0.55, -0.82)),
        LU:  (-10, 4,  8),
        LL:  (  8, 4,  8),
        LFT: (  0, 4,  8),
        RU:  ( 10, -4, -10),
        RL:  (  8, -4, -10),
        RFT: (  0, -4, -10),
    }
    built.append(ac.build_action(arm, "Chief_Command_Exile", [
        (1, chief_glare), (20, chief_glare), (38, chief_point), (72, chief_point),
    ]))

    # 6. Tossed_Sprawl (54f = 1.8s):
    #    Hurled crashing face-down onto rocky cave floor -> pushes up onto one knee gripping knife!
    sprawl_hit = {
        "hips_loc": (0.0, 0.10, -0.78),
        H:   (82,  10, -14),
        S0:  (84,   8, -12),
        S1:  (82,   6, -10),
        S2:  (78,   4,  -8),
        NK:  (72,   0,  -4),
        HD:  (66,  -8,  18),
        "ik_l": (( 0.34, -0.56, 0.08), ( 0.70, 0.0, 0.70)),
        "ik_r": ((-0.30, -0.60, 0.08), (-0.70, 0.0, 0.70), (0.1, -0.95, 0.1)),
        LU:  ( 86,  10,  6),
        LL:  (108,  10,  6),
        LFT: (132,  10,  6),
        RU:  ( 78, -12, -12),
        RL:  ( 96, -12, -12),
        RFT: (124, -12, -12),
    }
    sprawl_push = {
        "hips_loc": (0.0, -0.02, -0.62),
        H:   (52, 0, -4),
        S0:  (46, 0, -2),
        S1:  (40, 0,  0),
        S2:  (34, 0,  0),
        NK:  (18, 0,  0),
        HD:  ( 8, 0,  0),
        "ik_l": (( 0.28, -0.44, 0.08), ( 0.75, 0.35, 0.45)),
        "ik_r": ((-0.26, -0.42, 0.08), (-0.75, 0.35, 0.45), (0.0, -0.9, 0.2)),
        LU:  (-32,  6,  8),
        LL:  ( 84,  6,  8),
        LFT: ( 92,  6,  8),
        RU:  ( 32, -6, -8),
        RL:  ( 98, -6, -8),
        RFT: (110, -6, -8),
    }
    cave_kneel = {
        "hips_loc": (0.0, -0.08, -0.44),
        H:   (16, 0, -8),
        S0:  (20, 0, -8),
        S1:  (22, 0, -6),
        S2:  (22, 0, -4),
        NK:  ( 4, 0,  0),
        HD:  (-6, 0,  4),
        "ik_l": (( 0.22, -0.34, 0.46), ( 0.70, 0.40, -0.25)),
        "ik_r": ((-0.26, -0.30, 0.56), (-0.70, 0.45, -0.30), (0.04, -0.96, 0.24)),
        LU:  (-84,  4,  6),
        LL:  ( 10,  4,  6),
        LFT: (  0,  4,  6),
        RU:  (  8, -4, -6),
        RL:  ( 96, -4, -6),
        RFT: (106, -4, -6),
    }
    built.append(ac.build_action(arm, "Tossed_Sprawl", [
        (1, sprawl_hit), (14, sprawl_hit), (32, sprawl_push), (54, cave_kneel),
    ]))

    # 7. Trailer_Run (20f loop): Furious empty-handed sprint with STRAIGHT LOCKED WRISTS (LH==LF, RH==RF — zero wrist droop!)
    run_a = {
        "hips_loc": (0.0, 0.0, -0.04),
        H:   (12, 0, -10),
        S0:  (16, 0, -8),
        S1:  (18, 0, -4),
        S2:  (20, 0,  6),
        NK:  ( 8, 0,  0),
        HD:  ( 4, 0,  0),
        # Left arm forward (straight neutral wrist == forearm!)
        LA:  (-32,  14,  0),
        LF:  (-98,  10,  0),
        LH:  (-98,  10,  0),
        # Right arm back (straight neutral wrist == forearm!)
        RA:  ( 36, -14,  0),
        RF:  (-28, -10,  0),
        RH:  (-28, -10,  0),
        # Right leg driving forward, Left leg pushing back
        LU:  ( 34, 2, 0),
        LL:  ( 66, 2, 0),
        LFT: ( 72, 2, 0),
        RU:  (-44, -2, 0),
        RL:  ( 32, -2, 0),
        RFT: ( 12, -2, 0),
    }
    run_b = {
        "hips_loc": (0.0, 0.0, -0.04),
        H:   (12, 0,  10),
        S0:  (16, 0,   8),
        S1:  (18, 0,   4),
        S2:  (20, 0,  -6),
        NK:  ( 8, 0,   0),
        HD:  ( 4, 0,   0),
        LA:  ( 36,  14,  0),
        LF:  (-28,  10,  0),
        LH:  (-28,  10,  0),
        RA:  (-32, -14,  0),
        RF:  (-98, -10,  0),
        RH:  (-98, -10,  0),
        LU:  (-44, 2, 0),
        LL:  ( 32, 2, 0),
        LFT: ( 12, 2, 0),
        RU:  ( 34, -2, 0),
        RL:  ( 66, -2, 0),
        RFT: ( 72, -2, 0),
    }
    run_mid_a = ac.compose_pose(run_a, {
        "hips_loc": (0.0, 0.0, 0.02),
        LU: ( 12, 2, 0), LL: (52, 2, 0),
        RU: (-16, -2, 0), RL: (12, -2, 0),
    })
    run_mid_b = ac.compose_pose(run_b, {
        "hips_loc": (0.0, 0.0, 0.02),
        RU: ( 12, -2, 0), RL: (52, -2, 0),
        LU: (-16, 2, 0), LL: (12, 2, 0),
    })
    built.append(ac.build_action(arm, "Trailer_Run", [
        (1, run_a), (6, run_mid_a), (11, run_b), (16, run_mid_b), (21, run_a),
    ]))

    # 8. Trailer_Spear_Walk (28f loop): Steady warrior spear march with STRAIGHT LOCKED WRISTS (zero wrist droop!)
    sw_a = {
        "hips_loc": (0.0, 0.0, -0.02),
        H:   ( 6, 0, -6),
        S0:  ( 8, 0, -4),
        S1:  ( 8, 0, -2),
        S2:  ( 8, 0,  4),
        NK:  ( 2, 0,  0),
        HD:  ( 0, 0,  0),
        # Left arm relaxed swing with straight wrist
        LA:  (-16,  16, 0),
        LF:  (-48,  14, 0),
        LH:  (-48,  14, 0),
        # Right arm gripping spear shaft cleanly at hip level, pointing forward-up (0 deg wrist droop!)
        "ik_r": ((-0.26, -0.22, 0.96), (-0.75, 0.45, -0.35), (0.04, -0.94, 0.34)),
        LU:  ( 20, 2, 0), LL: (26, 2, 0), LFT: (18, 2, 0),
        RU:  (-24, -2, 0), RL: (14, -2, 0), RFT: ( 4, -2, 0),
    }
    sw_b = ac.compose_pose(sw_a, {
        H:   ( 6, 0,  6),
        S2:  ( 8, 0, -4),
        LA:  ( 18,  16, 0),
        LF:  (-22,  14, 0),
        LH:  (-22,  14, 0),
        "ik_r": ((-0.26, -0.25, 0.98), (-0.75, 0.45, -0.35), (0.04, -0.94, 0.34)),
        LU:  (-24, 2, 0), LL: (14, 2, 0), LFT: ( 4, 2, 0),
        RU:  ( 20, -2, 0), RL: (26, -2, 0), RFT: (18, -2, 0),
    })
    built.append(ac.build_action(arm, "Trailer_Spear_Walk", [
        (1, sw_a), (15, sw_b), (29, sw_a),
    ]))

    return built


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30

    bpy.ops.import_scene.fbx(filepath=ac.INPUT_FBX)
    arm = bpy.data.objects["Armature"]
    mesh_obj = bpy.data.objects["Player_Caveman"]
    ac.restore_ps1_materials(mesh_obj)

    built = make_trailer_actions(arm)
    act_map = {act.name: act for act, _ in built}

    # Push all 6 custom trailer actions onto NLA tracks for clean glTF 2.0 export
    arm.animation_data.action = None
    for act, (f0, f1) in built:
        track = arm.animation_data.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, int(f0), act)
        strip.action_frame_start = f0
        strip.action_frame_end = f1
        strip.name = act.name
        track.mute = False

    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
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
    print(f"Exported trailer story anims -> {OUT_GLB} ({os.path.getsize(OUT_GLB)} bytes)")

    # Mute NLA tracks so we can render clean contact sheet previews
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True

    # Mount knife & sleeping mat for accurate pose inspection
    knife = ac.attach_weapon_exact(arm, ac.KNIFE_GLB, "Prev_Knife", RH)
    club = ac.attach_weapon_exact(arm, CLUB_GLB, "Prev_Club", RH) if os.path.exists(CLUB_GLB) else None

    bm_g = bmesh.new()
    bmesh.ops.create_grid(bm_g, x_segments=1, y_segments=1, size=8.0)
    mg = bpy.data.meshes.new("Floor"); bm_g.to_mesh(mg); bm_g.free()
    floor = bpy.data.objects.new("Floor", mg); scene.collection.objects.link(floor)
    mf = bpy.data.materials.new("FMat"); mf.use_nodes = True
    mf.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.16, 0.12, 1.0)
    mf.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.96
    floor.data.materials.append(mf)

    world = bpy.data.worlds.new("W"); scene.world = world; world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.38, 0.44, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85

    sun_d = bpy.data.lights.new("Sun", type='SUN'); sun_d.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_d); scene.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(52), math.radians(15), math.radians(-38)), 'XYZ')

    cam_d = bpy.data.cameras.new("Cam"); cam_d.lens = 36.0
    cam = bpy.data.objects.new("Cam", cam_d); scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 420
    scene.render.resolution_y = 320

    shots = [
        ("Sleep_CrossLegged",   1, (-1.8, -1.3, 1.05), (0.06, -0.34, 0.34), False, False),
        ("Sleep_CrossLegged",  16, (-1.8, -1.3, 1.05), (0.06, -0.34, 0.34), False, False),
        ("Sleep_CrossLegged",   1, ( 1.6, -1.5, 1.00), (0.06, -0.34, 0.34), False, False),
        ("Trailer_Run",         1, (-1.4, -2.2, 1.25), (0.0,   0.0,  0.98), False, False),
        ("Trailer_Spear_Walk",  1, (-1.6, -2.4, 1.25), (0.0,   0.0,  0.98), False, False),
        ("Chief_Command_Exile",45, (-2.2, -3.1, 1.50), (0.0,  -0.2,  1.15), False, True),
    ]
    tmps = []
    for idx, (aname, frame, cloc, ctgt, sk, sc) in enumerate(shots):
        arm.animation_data.action = act_map[aname]
        scene.frame_set(frame)
        if knife: knife.hide_render = not sk
        if club: club.hide_render = not sc
        cam.location = Vector(cloc)
        cam.rotation_euler = (Vector(ctgt) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        p = os.path.join(BASE_DIR, "renders", f"_tmp_tr_{idx}_{aname}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tmps.append(p)
    ac.stitch_contact_sheet(tmps, OUT_SHEET, cols=3, cell_w=420, cell_h=320)
    for p in tmps:
        try: os.remove(p)
        except OSError: pass
    print("DONE! Rendered contact sheet ->", OUT_SHEET)


if __name__ == "__main__":
    main()
