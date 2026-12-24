import bpy
import bmesh
import math
import os
import shutil
import sys
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL PS1 — 1.5x BIG CAT PREDATORS (SABERTOOTH TIGER & MOUNTAIN LION)
# + FAR CRY PRIMAL SIGNATURE ANIMATIONS:
#   1. Native 1.5x scale baked cleanly into mesh, articulated rig & Root curves
#      (Sabertooth ~1.82m tall, Mountain Lion ~1.56m tall, Godot scale=(1,1,1)!)
#   2. Pounce_Neck (54f): Coil -> Airborne spring leap -> Pin shoulders & clamp
#      curved fangs straight onto prey's throat -> 3x violent neck-tear shakes ->
#      lethal rip-back roar!
#   3. Mount_Bite (66f): Explosive upward leap -> Latch & straddle onto Grizzly
#      Bear / Small Rhino's back (hind legs splayed gripping flanks, forepaws
#      clamped on shoulders) -> 3x savage neck-maul bite cycles dragging beast
#      down -> athletic kick-off dismount vault!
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
PREVIEW_OUT = os.path.join(RENDER_DIR, "preview_bigcat_predators.png")

SCALE_FACTOR = 1.5

os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)


def make_bigcat_signature_animations(arm, mesh_obj, bone_order):
    """Build Pounce_Neck (54f) and Mount_Bite (66f) for Sabertooth & Mountain Lion (1.0x coords before scaling)."""
    is_saber = (mesh_obj.name == "Mob_Sabertooth")
    h_scl = am.SPECIES_CFG[mesh_obj.name]["scale_h"]
    has_tail = "Tail_1" in bone_order

    def bonus(p, tl1=(0, 0, 0), tl2=(0, 0, 0)):
        out = dict(p)
        if has_tail:
            out["Tail_1"] = tl1
            out["Tail_2"] = tl2
        return out

    base = bonus({"root_loc": (0.0, 0.0, 0.0)}, tl1=(4, 0, 0), tl2=(8, 0, 0))

    # ==========================================================================
    # 1. Pounce_Neck (54f @ 30fps = 1.80s) — VỒ MỒI & CẮN CỔ (Far Cry Primal!)
    # ==========================================================================
    pn_coil = bonus({
        "root_loc": (0.0, 0.22, -0.06),
        "Root": (12, 0, 0), "Spine_B": (-10, 0, 0),
        "Neck": (10, 0, 0), "Head": (-14, 0, 0),
        "jaw_open": 28.0,
        "Leg_FL_U": (28, 0, 8), "Leg_FL_L": (38, 0, 0),
        "Leg_FR_U": (28, 0, -8), "Leg_FR_L": (38, 0, 0),
        "Leg_BL_U": (-34, 0, 0), "Leg_BL_L": (48, 0, 0),
        "Leg_BR_U": (-34, 0, 0), "Leg_BR_L": (48, 0, 0),
    }, tl1=(-16, 0, 32), tl2=(-22, 0, 56))

    pn_leap = bonus({
        "root_loc": (0.0, -0.45, h_scl * 0.28),
        "Root": (-22, 0, 0), "Spine_B": (16, 0, 0),
        "Neck": (-8, 0, 0), "Head": (18, 0, 0),
        "jaw_open": 44.0,
        "Leg_FL_U": (-68, 0, 16), "Leg_FL_L": (-18, 0, 8),
        "Leg_FR_U": (-68, 0, -16), "Leg_FR_L": (-18, 0, -8),
        "Leg_BL_U": (52, 0, 0), "Leg_BL_L": (30, 0, 0),
        "Leg_BR_U": (52, 0, 0), "Leg_BR_L": (30, 0, 0),
    }, tl1=(-28, 0, 0), tl2=(-38, 0, 0))

    # Pin prey shoulders & clamp saber fangs straight down onto throat!
    bite_n = 40 if is_saber else 34
    bite_h = 48 if is_saber else 42
    pn_clamp = bonus({
        "root_loc": (0.0, -0.52, -0.02),
        "Root": (20, 0, 0), "Spine_B": (6, 0, 0),
        "Neck": (bite_n, 0, 0), "Head": (bite_h, 0, 0),
        "jaw_open": 10.0,  # Jaws locked shut onto neck!
        "Leg_FL_U": (-34, 0, 16), "Leg_FL_L": (12, 0, 8),
        "Leg_FR_U": (-34, 0, -16), "Leg_FR_L": (12, 0, -8),
        "Leg_BL_U": (28, 0, 0), "Leg_BL_L": (18, 0, 0),
        "Leg_BR_U": (28, 0, 0), "Leg_BR_L": (18, 0, 0),
    }, tl1=(8, 0, 18), tl2=(14, 0, 32))

    # Violent neck-tear thrash Left -> Right -> Deep Left Rip!
    pn_tear_l = bonus({
        "root_loc": (0.0, -0.48, -0.01),
        "Root": (18, 6, -9), "Spine_B": (4, 0, 8),
        "Neck": (bite_n - 8, 12, 26), "Head": (bite_h - 10, 16, 36),
        "jaw_open": 12.0,
        "Leg_FL_U": (-32, 0, 18), "Leg_FL_L": (10, 0, 6),
        "Leg_FR_U": (-32, 0, -14), "Leg_FR_L": (10, 0, -6),
        "Leg_BL_U": (24, 0, 0), "Leg_BR_U": (24, 0, 0),
    }, tl1=(6, 0, -34), tl2=(12, 0, -56))

    pn_tear_r = bonus({
        "root_loc": (0.0, -0.46, -0.01),
        "Root": (18, -6, 9), "Spine_B": (4, 0, -8),
        "Neck": (bite_n - 6, -12, -26), "Head": (bite_h - 8, -16, -36),
        "jaw_open": 12.0,
        "Leg_FL_U": (-32, 0, 14), "Leg_FL_L": (10, 0, 6),
        "Leg_FR_U": (-32, 0, -18), "Leg_FR_L": (10, 0, -6),
        "Leg_BL_U": (24, 0, 0), "Leg_BR_U": (24, 0, 0),
    }, tl1=(6, 0, 34), tl2=(12, 0, 56))

    pn_yank = bonus({
        "root_loc": (0.0, -0.18, 0.04),
        "Root": (-14, 0, 0), "Spine_B": (-6, 0, 0),
        "Neck": (-20, 0, 6), "Head": (-26, 0, 8),
        "jaw_open": 32.0,  # Triumphant predatory roar pulling away!
        "Leg_FL_U": (-14, 0, 8), "Leg_FR_U": (-14, 0, -8),
        "Leg_BL_U": (16, 0, 0), "Leg_BR_U": (16, 0, 0),
    }, tl1=(-16, 0, -12), tl2=(-24, 0, -22))

    act_pounce_neck = am.build_action(arm, bone_order, "Pounce_Neck", [
        (1, base), (9, pn_coil), (16, pn_leap), (21, pn_clamp),
        (26, pn_tear_l), (31, pn_tear_r), (36, pn_tear_l), (41, pn_clamp),
        (46, pn_yank), (54, base),
    ], blend_name=f"{mesh_obj.name}_Pounce_Neck")

    # ==========================================================================
    # 2. Mount_Bite (66f @ 30fps = 2.20s) — LAO LÊN LƯNG CẮN CỔ / QUẬT NGÃ!
    #    (World parabolic jump & back-latch offset are driven live by Godot so
    #     the cat locks onto ANY moving Grizzly Bear or Small Rhino's back!)
    # ==========================================================================
    mb_launch = bonus({
        "root_loc": (0.0, 0.14, -0.05),
        "Root": (-28, 0, 0), "Spine_B": (12, 0, 0),
        "Neck": (-16, 0, 0), "Head": (12, 0, 0),
        "jaw_open": 38.0,
        # Front claws reaching high up to hook the giant's shoulders; hind legs thrusting!
        "Leg_FL_U": (-74, 0, 18), "Leg_FL_L": (-14, 0, 10),
        "Leg_FR_U": (-74, 0, -18), "Leg_FR_L": (-14, 0, -10),
        "Leg_BL_U": (56, 0, 0), "Leg_BL_L": (34, 0, 0),
        "Leg_BR_U": (56, 0, 0), "Leg_BR_L": (34, 0, 0),
    }, tl1=(-30, 0, 0), tl2=(-40, 0, 0))

    # Straddle & grip the giant's curved back: legs splayed around ribs/shoulders, fangs poised!
    mb_latch = bonus({
        "root_loc": (0.0, 0.0, -0.14),
        "Root": (14, 0, 0), "Spine_B": (14, 0, 0),
        "Neck": (26, 0, 0), "Head": (24, 0, 0),
        "jaw_open": 42.0,
        # Forepaws hooked tightly over the giant's shoulders; hind claws dug into flanks!
        "Leg_FL_U": (-28, -22, 18), "Leg_FL_L": (32, -14, 8),
        "Leg_FR_U": (-28,  22, -18), "Leg_FR_L": (32,  14, -8),
        "Leg_BL_U": ( 22, -26, 12), "Leg_BL_L": (36, -16, 0),
        "Leg_BR_U": ( 22,  26, -12), "Leg_BR_L": (36,  16, 0),
    }, tl1=(-14, 0, 22), tl2=(-20, 0, 38))

    # Bite 1: Plunge fangs deep into neck/shoulder hump & wrench left!
    mb_bite_l = bonus({
        "root_loc": (0.0, -0.06, -0.18),
        "Root": (20, 8, -8), "Spine_B": (16, 4, 8),
        "Neck": (42, 14, 24), "Head": (48, 18, 32),
        "jaw_open": 10.0,
        "Leg_FL_U": (-32, -24, 20), "Leg_FL_L": (38, -16, 10),
        "Leg_FR_U": (-26,  24, -18), "Leg_FR_L": (34,  16, -8),
        "Leg_BL_U": ( 26, -28, 14), "Leg_BL_L": (42, -18, 0),
        "Leg_BR_U": ( 20,  28, -12), "Leg_BR_L": (38,  18, 0),
    }, tl1=(-10, 0, -40), tl2=(-14, 0, -64))

    # Rear head up roaring between bites!
    mb_rear_bite = bonus({
        "root_loc": (0.0, 0.04, -0.10),
        "Root": (6, 0, 0), "Spine_B": (12, 0, 0),
        "Neck": (-8, 0, 0), "Head": (-14, 0, 0),
        "jaw_open": 44.0,
        "Leg_FL_U": (-24, -22, 18), "Leg_FL_L": (28, -14, 8),
        "Leg_FR_U": (-24,  22, -18), "Leg_FR_L": (28,  14, -8),
        "Leg_BL_U": ( 22, -26, 12), "Leg_BL_L": (36, -16, 0),
        "Leg_BR_U": ( 22,  26, -12), "Leg_BR_L": (36,  16, 0),
    }, tl1=(-22, 0, 12), tl2=(-32, 0, 22))

    # Bite 2: Slam fangs down & wrench right!
    mb_bite_r = bonus({
        "root_loc": (0.0, -0.08, -0.19),
        "Root": (22, -8, 8), "Spine_B": (16, -4, -8),
        "Neck": (44, -14, -24), "Head": (50, -18, -32),
        "jaw_open": 10.0,
        "Leg_FL_U": (-26, -24, 18), "Leg_FL_L": (34, -16, 8),
        "Leg_FR_U": (-32,  24, -20), "Leg_FR_L": (38,  16, -10),
        "Leg_BL_U": ( 20, -28, 12), "Leg_BL_L": (38, -18, 0),
        "Leg_BR_U": ( 26,  28, -14), "Leg_BR_L": (42,  18, 0),
    }, tl1=(-10, 0, 40), tl2=(-14, 0, 64))

    # Bite 3: Full-weight downward takedown drag-clamp!
    mb_drag_down = bonus({
        "root_loc": (0.0, 0.06, -0.22),
        "Root": (26, 5, -5), "Spine_B": (18, 2, 6),
        "Neck": (46, 10, 16), "Head": (52, 12, 22),
        "jaw_open": 12.0,
        "Leg_FL_U": (-38, -26, 22), "Leg_FL_L": (42, -16, 10),
        "Leg_FR_U": (-38,  26, -22), "Leg_FR_L": (42,  16, -10),
        "Leg_BL_U": ( 30, -30, 16), "Leg_BL_L": (46, -18, 0),
        "Leg_BR_U": ( 30,  30, -16), "Leg_BR_L": (46,  18, 0),
    }, tl1=(6, 0, -28), tl2=(12, 0, -48))

    # Kick-off dismount vault cleanly back onto the ground!
    mb_dismount = bonus({
        "root_loc": (0.0, 0.24, 0.14),
        "Root": (-18, 0, 0), "Spine_B": (10, 0, 0),
        "Neck": (-10, 0, 0), "Head": (-8, 0, 0),
        "jaw_open": 20.0,
        "Leg_FL_U": (-44, 0, 8), "Leg_FL_L": (-10, 0, 0),
        "Leg_FR_U": (-44, 0, -8), "Leg_FR_L": (-10, 0, 0),
        "Leg_BL_U": (46, 0, 0), "Leg_BL_L": (26, 0, 0),
        "Leg_BR_U": (46, 0, 0), "Leg_BR_L": (26, 0, 0),
    }, tl1=(-26, 0, 0), tl2=(-34, 0, 0))

    act_mount_bite = am.build_action(arm, bone_order, "Mount_Bite", [
        (1, base), (8, mb_launch), (14, mb_latch),
        (20, mb_bite_l), (25, mb_bite_r), (30, mb_rear_bite),
        (35, mb_bite_r), (40, mb_bite_l), (47, mb_drag_down),
        (53, mb_dismount), (66, base),
    ], blend_name=f"{mesh_obj.name}_Mount_Bite")

    return [act_pounce_neck, act_mount_bite]


def apply_native_scale(arm, mesh_obj, built_actions, factor):
    """Uniformly scale mesh vertices, rest armature bones, and Root location curves by `factor`!"""
    for v in mesh_obj.data.vertices:
        v.co *= factor
    mesh_obj.data.update()

    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in arm.data.edit_bones:
        eb.head *= factor
        eb.tail *= factor
    bpy.ops.object.mode_set(mode='OBJECT')

    for _aname, act, _fr in built_actions:
        for fc in am.get_action_fcurves(act):
            if fc.data_path.endswith('.location'):
                for kp in fc.keyframe_points:
                    kp.co.y *= factor
                    kp.handle_left.y *= factor
                    kp.handle_right.y *= factor
                fc.update()


def upgrade_single_cat(mesh_name, out_glb_name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.open_mainfile(filepath=IN_BLEND)
    scene = bpy.context.scene
    scene.render.fps = 30
    mobs_col = bpy.data.collections.get("Mobs_Faceted_LowPoly") or scene.collection

    mesh_obj = bpy.data.objects.get(mesh_name)
    old_arm = bpy.data.objects.get(mesh_name + "_Rig")
    if mesh_obj is None or old_arm is None:
        raise RuntimeError(f"Missing {mesh_name} in {IN_BLEND}")

    arm, bone_order = am.rebuild_and_skin_mob(mesh_obj, old_arm, mobs_col)
    built = am.make_mob_animations(arm, mesh_obj, bone_order)
    built.extend(make_bigcat_signature_animations(arm, mesh_obj, bone_order))

    # Bake native 1.5x scale into mesh, skeleton & Root location curves!
    apply_native_scale(arm, mesh_obj, built, SCALE_FACTOR)

    # Push all 7 animations onto cleanly named NLA tracks
    arm.animation_data.action = None
    for aname, act, (f0, f1) in built:
        tr = arm.animation_data.nla_tracks.new()
        tr.name = aname
        st = tr.strips.new(aname, int(f0), act)
        st.action_frame_start = f0
        st.action_frame_end = f1
        st.name = aname
        tr.mute = False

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
    print(f"EXPORTED 1.5x {out_glb_name}: size=({max(xs)-min(xs):.2f} x {max(ys)-min(ys):.2f} x {max(zs)-min(zs):.2f})m, min_z={min(zs):.3f}, actions={[n for n,_,_ in built]}")


def render_bigcat_preview():
    """Render a crisp showcase comparing 1.5x Sabertooth & Mountain Lion against Grizzly Bear & Mountain Goat!"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filter_size = 0.01

    world = bpy.data.worlds.new("CatPreviewWorld")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.42, 0.44, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.78

    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=30.0)
    mg = bpy.data.meshes.new("Floor")
    bm.to_mesh(mg)
    bm.free()
    fl = bpy.data.objects.new("Floor", mg)
    scene.collection.objects.link(fl)
    fm = bpy.data.materials.new("FloorMat")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.24, 0.30, 0.18, 1.0)
    fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    fl.data.materials.append(fm)

    sun_d = bpy.data.lights.new("Sun", type='SUN')
    sun_d.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_d)
    sun.rotation_euler = Euler((math.radians(50), math.radians(16), math.radians(-38)), 'XYZ')
    scene.collection.objects.link(sun)

    fill_d = bpy.data.lights.new("Fill", type='AREA')
    fill_d.energy = 380.0
    fill_d.size = 5.0
    fill = bpy.data.objects.new("Fill", fill_d)
    fill.location = Vector((5.0, -6.5, 4.0))
    fill.rotation_euler = (Vector((0, 0, 1.5)) - fill.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(fill)

    def spawn_glb(fname, loc, yaw, action_sub="", frame=1):
        p = os.path.join(DEMO_MOBS_DIR, fname)
        if not os.path.exists(p):
            return
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        added = [o for o in bpy.data.objects if o not in before]
        arm = next((o for o in added if o.type == 'ARMATURE'), None)
        for o in added:
            if o.parent is None:
                o.location = Vector(loc)
                o.rotation_euler = Euler((0.0, 0.0, yaw), 'XYZ')
        if arm and arm.animation_data and action_sub:
            for tr in arm.animation_data.nla_tracks:
                tr.mute = True
            for a in bpy.data.actions:
                if action_sub in a.name:
                    arm.animation_data.action = a
                    break
            scene.frame_set(frame)

    # Left: 1.5x Sabertooth mounted on Grizzly Bear's back biting its neck!
    spawn_glb("mob_grizzly_bear.glb",  (-3.2, 0.0, 0.0),  0.48, "Idle", 1)
    spawn_glb("mob_sabertooth.glb",    (-3.2, 0.0, 1.38), 0.48, "Mount_Bite", 20)
    # Right: 1.5x Mountain Lion pouncing & clamping throat on Mountain Goat!
    spawn_glb("mob_mountain_goat.glb", ( 2.6, -0.6, 0.0), -0.45, "Idle", 1)
    spawn_glb("mob_mountain_lion.glb", ( 3.2,  0.5, 0.0), -0.45, "Pounce_Neck", 21)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 38.0
    cam = bpy.data.objects.new("Cam", cam_d)
    cam.location = Vector((-0.2, -10.8, 2.9))
    cam.rotation_euler = (Vector((-0.2, 0.0, 1.35)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.filepath = PREVIEW_OUT
    bpy.ops.render.render(write_still=True)
    print("RENDERED BIG CAT PREVIEW ->", PREVIEW_OUT)


def main():
    upgrade_single_cat("Mob_Sabertooth",    "mob_sabertooth.glb")
    upgrade_single_cat("Mob_Mountain_Lion", "mob_mountain_lion.glb")
    render_bigcat_preview()
    print("DONE! 1.5x Sabertooth & Mountain Lion with Pounce_Neck + Mount_Bite ready!")


if __name__ == "__main__":
    main()
