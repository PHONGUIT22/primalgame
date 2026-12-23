import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — FACETED LOW-POLY MOBS (STYLE MATCHED TO Bear_LowPoly(1).blend)
# Pipeline: Exact Solid Primitives (Ellipsoids, Tapered Capsules, Boxes)
#           -> Voxel Remesh (100% watertight single mesh, zero shrinkage!)
#           -> Gentle Smooth -> Flat-Foot Grounding at Z = 0.0
#           -> Symmetric Collapse Decimate (~260-360 crisp flat-shaded polys)
#           -> Multi-Material Face Assignment -> Armature Rig
#           -> Godot .glb Export + Stylized Studio Renders
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
BLEND_OUT = os.path.join(BASE_DIR, "blender", "primal_mobs.blend")
EXPORT_DIR = os.path.join(BASE_DIR, "exports", "mobs")
RENDER_DIR = os.path.join(BASE_DIR, "renders")

os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_to_collection(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def set_flat_shading(obj):
    if obj.type != 'MESH':
        return
    mesh = obj.data
    n = len(mesh.polygons)
    if n > 0:
        mesh.polygons.foreach_set("use_smooth", [False] * n)
    mesh.update()


def make_matte_mat(name, color, roughness=0.84, specular=0.18):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


# ==============================================================================
# EXACT SOLID-VOXEL TO FACETED LOW-POLY SCULPTING ENGINE
# ==============================================================================

def _add_ellipsoid_bm(bm, center, radii, rot_deg=(0, 0, 0), subdiv=3):
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    rx, ry, rz = radii
    for v in ret["verts"]:
        v.co.x *= rx
        v.co.y *= ry
        v.co.z *= rz
        v.co = rot_m @ v.co + c


def _add_box_bm(bm, center, half_extents, rot_deg=(0, 0, 0)):
    ret = bmesh.ops.create_cube(bm, size=2.0)
    rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
    c = Vector(center)
    hx, hy, hz = half_extents
    for v in ret["verts"]:
        v.co.x *= hx
        v.co.y *= hy
        v.co.z *= hz
        v.co = rot_m @ v.co + c


def _add_capsule_bm(bm, p0, p1, r0, r1, scale_xy=(1.0, 1.0), segs=14, cap_rings=4):
    """
    Create a watertight tapered capsule between p0 (radius r0) and p1 (radius r1).
    scale_xy=(sx, sy) stretches cross-section along local side (world-X biased) and ortho axes.
    """
    v0 = Vector(p0)
    v1 = Vector(p1)
    axis = v1 - v0
    length = axis.length
    if length < 1e-5:
        _add_ellipsoid_bm(bm, p0, (r0 * scale_xy[0], r0 * scale_xy[1], r0), subdiv=2)
        return

    z_dir = axis / length
    # Choose consistent local X (lateral) axis aligned as closely as possible to world X
    ref_x = Vector((1.0, 0.0, 0.0))
    if abs(z_dir.dot(ref_x)) > 0.92:
        ref_x = Vector((0.0, 1.0, 0.0))
    y_dir = z_dir.cross(ref_x).normalized()
    x_dir = y_dir.cross(z_dir).normalized()

    sx, sy = scale_xy
    rings = []

    # Bottom hemisphere cap around v0 (from pole up to equator)
    pole0 = bm.verts.new(v0 - z_dir * r0)
    for k in range(1, cap_rings):
        ang = -math.pi * 0.5 + (math.pi * 0.5) * (k / cap_rings)
        ring_r = r0 * math.cos(ang)
        z_off = r0 * math.sin(ang)
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            pos = v0 + z_dir * z_off + (x_dir * (math.cos(a) * sx) + y_dir * (math.sin(a) * sy)) * ring_r
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    # Shaft rings from v0 to v1 (4 steps for smooth taper)
    shaft_steps = 4
    for i in range(shaft_steps + 1):
        t = i / shaft_steps
        center = v0.lerp(v1, t)
        r = r0 * (1.0 - t) + r1 * t
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            pos = center + (x_dir * (math.cos(a) * sx) + y_dir * (math.sin(a) * sy)) * r
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    # Top hemisphere cap around v1 (from equator to pole)
    for k in range(1, cap_rings):
        ang = (math.pi * 0.5) * (k / cap_rings)
        ring_r = r1 * math.cos(ang)
        z_off = r1 * math.sin(ang)
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            pos = v1 + z_dir * z_off + (x_dir * (math.cos(a) * sx) + y_dir * (math.sin(a) * sy)) * ring_r
            ring.append(bm.verts.new(pos))
        rings.append(ring)
    pole1 = bm.verts.new(v1 + z_dir * r1)

    # Connect poles & rings
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((pole0, rings[0][sn], rings[0][s]))
    for i in range(len(rings) - 1):
        ra = rings[i]
        rb = rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((ra[s], ra[sn], rb[sn], rb[s]))
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((rings[-1][s], rings[-1][sn], pole1))


def count_mesh_components(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    visited = set()
    sizes = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        cnt = 0
        while stack:
            cur = stack.pop()
            if cur.index in visited:
                continue
            visited.add(cur.index)
            cnt += 1
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    stack.append(ov)
        sizes.append(cnt)
    bm.free()
    sizes.sort(reverse=True)
    return sizes


def build_faceted_body(name, elements, voxel_size=0.032, smooth_iters=3, target_faces=300,
                       flatten_ground=True, col=None):
    """
    Build a 100% watertight, exact-proportion, faceted low-poly animal body:
      1. Assemble exact solid overlapping primitives (ELLIPSOID, CAPSULE, BOX).
      2. Voxel Remesh fuses every part (body, head, snout, ears, legs, paws, tail)
         into ONE seamless manifold mesh with zero 57% metaball shrinkage.
      3. Gentle Smooth rounds voxel stair-stepping while preserving chunky volume.
      4. Optionally flatten sole vertices cleanly at Z = 0.0 (no Z-drift!).
      5. Symmetrically Collapse Decimate (along X) to crisp stylized low-poly facets.
      6. Apply 100% Flat Shading.

    Element tuple formats:
      ('ELLIPSOID', center, radii_xyz, rot_deg, mirror_x)
      ('CAPSULE',   p0, p1, r0, r1, scale_xy, mirror_x)
      ('BOX',       center, half_extents_xyz, rot_deg, mirror_x)
    """
    bm = bmesh.new()

    for elem in elements:
        etype = elem[0]
        if etype == 'ELLIPSOID':
            _, center, radii, rot_deg, mirror_x = elem
            _add_ellipsoid_bm(bm, center, radii, rot_deg)
            if mirror_x and abs(center[0]) > 1e-4:
                _add_ellipsoid_bm(bm, (-center[0], center[1], center[2]), radii,
                                  (rot_deg[0], -rot_deg[1], -rot_deg[2]))
        elif etype == 'CAPSULE':
            _, p0, p1, r0, r1, scale_xy, mirror_x = elem
            _add_capsule_bm(bm, p0, p1, r0, r1, scale_xy)
            if mirror_x and (abs(p0[0]) > 1e-4 or abs(p1[0]) > 1e-4):
                _add_capsule_bm(bm, (-p0[0], p0[1], p0[2]), (-p1[0], p1[1], p1[2]), r0, r1, scale_xy)
        elif etype == 'BOX':
            _, center, half_extents, rot_deg, mirror_x = elem
            _add_box_bm(bm, center, half_extents, rot_deg)
            if mirror_x and abs(center[0]) > 1e-4:
                _add_box_bm(bm, (-center[0], center[1], center[2]), half_extents,
                            (rot_deg[0], -rot_deg[1], -rot_deg[2]))
        else:
            raise ValueError(f"Unknown element type: {etype}")

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    if col is not None:
        col.objects.link(obj)
    else:
        bpy.context.scene.collection.objects.link(obj)

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    # 1. Voxel Remesh -> guaranteed seamless watertight fusion
    rem = obj.modifiers.new("VoxelRemesh", 'REMESH')
    rem.mode = 'VOXEL'
    rem.voxel_size = voxel_size
    rem.adaptivity = 0.0
    rem.use_smooth_shade = False
    bpy.ops.object.modifier_apply(modifier=rem.name)

    # 2. Gentle Smooth -> clean organic muscle flow without shrinking volume
    if smooth_iters > 0:
        sm = obj.modifiers.new("Smooth", 'SMOOTH')
        sm.factor = 0.5
        sm.iterations = smooth_iters
        bpy.ops.object.modifier_apply(modifier=sm.name)

    # 3. Flatten paw soles cleanly onto Z = 0.0 BEFORE decimation so soles stay crisp & flat
    if flatten_ground:
        for v in obj.data.vertices:
            if v.co.z < 0.0:
                v.co.z = 0.0
        obj.data.update()

    # 4. Symmetric Collapse Decimate to stylized low-poly count (like Bear_LowPoly(1))
    cur_faces = max(1, len(obj.data.polygons))
    ratio = min(1.0, max(0.002, target_faces / cur_faces))
    dec = obj.modifiers.new("Decimate", 'DECIMATE')
    dec.decimate_type = 'COLLAPSE'
    dec.ratio = ratio
    dec.use_symmetry = True
    dec.symmetry_axis = 'X'
    bpy.ops.object.modifier_apply(modifier=dec.name)

    # Keep feet strictly flush on Z = 0.0 after decimation & remove any degenerate geometry
    if flatten_ground:
        min_z = min(v.co.z for v in obj.data.vertices)
        if min_z < 0.0:
            for v in obj.data.vertices:
                if v.co.z < 0.0:
                    v.co.z = 0.0
        elif min_z > 0.005:
            for v in obj.data.vertices:
                v.co.z -= min_z

    bm_clean = bmesh.new()
    bm_clean.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm_clean, verts=bm_clean.verts, dist=0.002)
    bmesh.ops.dissolve_degenerate(bm_clean, dist=0.002, edges=bm_clean.edges)
    bmesh.ops.recalc_face_normals(bm_clean, faces=bm_clean.faces)
    bm_clean.to_mesh(obj.data)
    bm_clean.free()
    obj.data.validate(verbose=False)
    obj.data.update()

    set_flat_shading(obj)
    if col is not None:
        link_to_collection(obj, col)
    return obj


def add_lowpoly_tube_to_mesh(bm, points, radii, segments=5, mat_index=0):
    """Append a crisp low-poly faceted tapered tube (horns, tusks, fangs, curved tails)."""
    rings = []
    n = len(points)
    for i in range(n):
        p = Vector(points[i])
        r = radii[i]
        if i == 0:
            tangent = (Vector(points[1]) - p).normalized()
        elif i == n - 1:
            tangent = (p - Vector(points[i - 1])).normalized()
        else:
            tangent = (Vector(points[i + 1]) - Vector(points[i - 1])).normalized()

        up = Vector((0, 0, 1))
        if abs(tangent.dot(up)) > 0.92:
            up = Vector((1, 0, 0))
        side = tangent.cross(up).normalized()
        ortho = side.cross(tangent).normalized()

        ring = []
        for s in range(segments):
            ang = 2.0 * math.pi * s / segments
            offset = (side * math.cos(ang) + ortho * math.sin(ang)) * r
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for i in range(n - 1):
        r1 = rings[i]
        r2 = rings[i + 1]
        for s in range(segments):
            sn = (s + 1) % segments
            f = bm.faces.new((r1[s], r1[sn], r2[sn], r2[s]))
            f.material_index = mat_index
            f.smooth = False

    f0 = bm.faces.new(list(reversed(rings[0])))
    f0.material_index = mat_index
    f0.smooth = False
    f1 = bm.faces.new(rings[-1])
    f1.material_index = mat_index
    f1.smooth = False


def append_faceted_details(body_obj, builder_fn):
    """Edit body_obj's bmesh in-place to append crisp low-poly horns/tusks/fangs rooted inside the body."""
    bm = bmesh.new()
    bm.from_mesh(body_obj.data)
    builder_fn(bm)
    bm.to_mesh(body_obj.data)
    bm.free()
    body_obj.data.validate(verbose=False)
    body_obj.data.update()
    set_flat_shading(body_obj)


def add_surface_eyes(body_obj, target_y, target_z, eye_radius, mat_eye_idx,
                     mat_glint_idx=None, forward_bias=0.35, embed_ratio=0.14,
                     scale_xyz=(1.0, 1.0, 0.62), subdiv=1):
    """
    Raycast symmetrically onto the actual decimated head surface and embed sleek,
    flush low-poly faceted eyes directly into the mesh (never floating, never bulging).
    Optional catchlight is flattened right onto the eye facet so it never protrudes in silhouette.
    """
    origin = Vector((-2.5, target_y - forward_bias, target_z))
    direction = (Vector((0.0, target_y, target_z)) - origin).normalized()
    hit, loc, norm, _ = body_obj.ray_cast(origin, direction)
    if not hit:
        # Fallback: lateral raycast from -X
        origin = Vector((-2.5, target_y, target_z))
        direction = Vector((1.0, 0.0, 0.0))
        hit, loc, norm, _ = body_obj.ray_cast(origin, direction)
    if not hit:
        print(f"WARNING: Eye raycast missed on {body_obj.name} at y={target_y}, z={target_z}")
        return

    norm = norm.normalized()
    # Embed center slightly inward along surface normal so eye hugs the skull cleanly
    base_center_l = loc - norm * (eye_radius * embed_ratio)
    base_center_r = Vector((-base_center_l.x, base_center_l.y, base_center_l.z))
    norm_r = Vector((-norm.x, norm.y, norm.z)).normalized()
    eye_depth = eye_radius * scale_xyz[2]

    def build_eyes(bm):
        for center, n in ((base_center_l, norm), (base_center_r, norm_r)):
            ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=eye_radius)
            verts = ret["verts"]
            vert_set = set(verts)
            # Align flattened eye directly with outward surface normal
            rot_m = n.to_track_quat('Z', 'Y').to_matrix().to_4x4()
            for v in verts:
                v.co.x *= scale_xyz[0]
                v.co.y *= scale_xyz[1]
                v.co.z *= scale_xyz[2]
                v.co = rot_m @ v.co + center
            for f in bm.faces:
                if all(v in vert_set for v in f.verts):
                    f.material_index = mat_eye_idx
                    f.smooth = False

            if mat_glint_idx is not None:
                glint_r = eye_radius * 0.25
                tangent_up = Vector((0.0, -0.25, 1.0))
                tangent_up = (tangent_up - n * tangent_up.dot(n)).normalized()
                # Hug outer front-upper surface of the flattened eyeball (never sticks out!)
                glint_pos = center + n * (eye_depth * 0.88) + tangent_up * (eye_radius * 0.28)
                ret_g = bmesh.ops.create_icosphere(bm, subdivisions=0, radius=glint_r)
                gverts = ret_g["verts"]
                gset = set(gverts)
                for v in gverts:
                    v.co.z *= 0.25
                    v.co = rot_m @ v.co + glint_pos
                for f in bm.faces:
                    if all(v in gset for v in f.verts):
                        f.material_index = mat_glint_idx
                        f.smooth = False

    append_faceted_details(body_obj, build_eyes)


def assign_face_materials(obj, rules):
    """
    Assign material_index per polygon based on polygon center (x, y, z) and normal.
    Each rule is (mat_index, predicate(center, normal)). Later rules override earlier ones.
    """
    for poly in obj.data.polygons:
        poly.material_index = 0
        c = poly.center
        n = poly.normal
        for mat_idx, pred in rules:
            if pred(c, n):
                poly.material_index = mat_idx
    obj.data.update()


# ==============================================================================
# ARMATURE RIGGING (GODOT-READY)
# ==============================================================================

def rig_lowpoly_mob(name, mesh_obj, bones_spec, col):
    arm_data = bpy.data.armatures.new(name + "_Arm")
    arm_obj = bpy.data.objects.new(name + "_Rig", arm_data)
    col.objects.link(arm_obj)

    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')

    edit_bones = arm_data.edit_bones
    created = {}
    for bname, head, tail, parent_name in bones_spec:
        b = edit_bones.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_name and parent_name in created:
            b.parent = created[parent_name]
        created[bname] = b

    bpy.ops.object.mode_set(mode='OBJECT')

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj

    bone_mids = [(bname, (Vector(h) + Vector(t)) * 0.5) for bname, h, t, _ in bones_spec]
    vgs = {bname: mesh_obj.vertex_groups.new(name=bname) for bname, _ in bone_mids}

    for v in mesh_obj.data.vertices:
        p = v.co
        dists = sorted((((p - mid).length, bname) for bname, mid in bone_mids), key=lambda x: x[0])
        d0, b0 = dists[0]
        if len(dists) > 1 and dists[1][0] < d0 * 1.6:
            d1, b1 = dists[1]
            w0 = 1.0 / max(d0, 0.02)
            w1 = 1.0 / max(d1, 0.02)
            s = w0 + w1
            vgs[b0].add([v.index], w0 / s, 'REPLACE')
            vgs[b1].add([v.index], w1 / s, 'REPLACE')
        else:
            vgs[b0].add([v.index], 1.0, 'REPLACE')

    return arm_obj


# ==============================================================================
# 1. GRIZZLY BEAR — MASSIVE, BEEFY, WILD-EYED PREHISTORIC CAVE BEAR
#    Proportions: ~2.95m long, ~1.58m wide, ~1.88m tall (towering muscular hump!)
#    Single watertight Voxel-Remeshed low-poly body (~430 crisp flat facets) +
#    sculpted angry brow ridges, wide jowls, blocky clawed paws, & fierce wild eyes.
# ==============================================================================

def build_grizzly_bear(col):
    # High-contrast grizzly palette: warm chestnut flanks + dark espresso hump/legs + bone claws
    mat_body  = make_matte_mat("bear_body",  (0.20, 0.088, 0.040), roughness=0.86, specular=0.14)
    mat_paws  = make_matte_mat("bear_paws",  (0.036, 0.016, 0.010), roughness=0.88, specular=0.12)
    mat_mane  = make_matte_mat("bear_mane",  (0.082, 0.035, 0.017), roughness=0.90, specular=0.12)
    mat_claw  = make_matte_mat("bear_claw",  (0.46, 0.39, 0.30), roughness=0.48, specular=0.35)
    mat_eye   = make_matte_mat("mob_eye",    (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_wild  = make_matte_mat("bear_wild",  (1.00, 0.44, 0.05), roughness=0.14, specular=0.90)
    bsdf_w = mat_wild.node_tree.nodes.get("Principled BSDF")
    if bsdf_w and "Emission Color" in bsdf_w.inputs:
        bsdf_w.inputs["Emission Color"].default_value = (1.0, 0.38, 0.04, 1.0)
        bsdf_w.inputs["Emission Strength"].default_value = 0.78

    elements = [
        # --- MASSIVE BARREL TORSO & TOWERING CAVE-BEAR SHOULDER HUMP ---
        ('CAPSULE',   (0.0, -0.44, 1.18), (0.0,  0.50, 1.18), 0.61, 0.59, (1.14, 0.96), False),
        # Towering muscular grizzly hump & broad upper back
        ('ELLIPSOID', (0.0, -0.38, 1.48), (0.59, 0.54, 0.42), (-10, 0, 0), False),
        ('ELLIPSOID', (0.0,  0.34, 1.36), (0.61, 0.56, 0.38), (6, 0, 0), False),
        ('ELLIPSOID', (0.0,  0.72, 1.14), (0.59, 0.46, 0.46), (12, 0, 0), False),
        # Deep massive tank chest/brisket pushing between wide front shoulders
        ('ELLIPSOID', (0.0, -0.52, 0.98), (0.56, 0.44, 0.42), (8, 0, 0), False),
        # Integrated stubby tail
        ('ELLIPSOID', (0.0,  1.15, 1.06), (0.14, 0.14, 0.13), (0, 0, 0), False),

        # --- BULL-THICK NECK, SCULPTED ANGRY BROW, WIDE JOWLS & HEAVY SNOUT ---
        ('CAPSULE',   (0.0, -0.48, 1.28), (0.0, -0.98, 1.24), 0.52, 0.41, (1.10, 0.94), False),
        # Broad blocky skull + flared muscular cheeks/jowls
        ('ELLIPSOID', (0.0, -1.10, 1.24), (0.44, 0.35, 0.33), (8, 0, 0), False),
        ('ELLIPSOID', (0.28, -1.06, 1.14), (0.22, 0.24, 0.20), (4, 10, -12), True),
        # Sculpted heavy slanted brow ridge overhanging both eye sockets!
        ('BOX',       (0.19, -1.27, 1.34), (0.16, 0.12, 0.068), (16, 22, -16), True),
        # Broad powerful bear snout + thick snarling lower jaw
        ('CAPSULE',   (0.0, -1.22, 1.08), (0.0, -1.60, 1.00), 0.26, 0.165, (1.10, 0.92), False),
        ('CAPSULE',   (0.0, -1.06, 0.96), (0.0, -1.50, 0.91), 0.24, 0.145, (1.10, 0.86), False),

        # --- THICK, SLIGHTLY LAID-BACK LOW-POLY EARS ---
        ('ELLIPSOID', (0.29, -1.02, 1.50), (0.105, 0.072, 0.125), (-10, 20, -16), True),

        # --- HUGE MUSCULAR WIDE-STANCE FRONT ARMS & BLOCKY PAWS ---
        ('CAPSULE',   (0.44, -0.48, 1.14), (0.44, -0.54, 0.58), 0.35, 0.25, (1.02, 1.10), True),
        ('CAPSULE',   (0.44, -0.54, 0.60), (0.43, -0.58, 0.15), 0.25, 0.20, (1.02, 1.04), True),
        ('CAPSULE',   (0.43, -0.58, 0.14), (0.43, -0.74, 0.04), 0.205, 0.180, (1.08, 0.78), True),
        ('ELLIPSOID', (0.43, -0.66, 0.05), (0.21, 0.25, 0.11), (0, 0, 0), True),

        # --- POWERFUL THICK HIND LEGS & BROAD FLAT PAWS ---
        ('CAPSULE',   (0.44,  0.58, 1.14), (0.44,  0.76, 0.56), 0.37, 0.24, (1.00, 1.14), True),
        ('CAPSULE',   (0.44,  0.76, 0.58), (0.42,  0.66, 0.15), 0.24, 0.195, (1.02, 1.04), True),
        ('CAPSULE',   (0.42,  0.66, 0.14), (0.42,  0.50, 0.04), 0.195, 0.172, (1.08, 0.78), True),
        ('ELLIPSOID', (0.42,  0.58, 0.05), (0.20, 0.24, 0.11), (0, 0, 0), True),
    ]

    mesh_obj = build_faceted_body(
        "Mob_Grizzly_Bear", elements,
        voxel_size=0.030, smooth_iters=2, target_faces=430,
        flatten_ground=True, col=col,
    )
    mesh_obj.data.materials.clear()
    for m in (mat_body, mat_paws, mat_mane, mat_claw, mat_eye, mat_wild):
        mesh_obj.data.materials.append(m)

    # Rich wild grizzly shading: dark espresso lower legs/paws, dorsal hump crest & muzzle mask
    assign_face_materials(mesh_obj, [
        (2, lambda c, n: c.z < 0.52),                                                        # Dark espresso forearms/shins
        (2, lambda c, n: c.z > 1.54 and -0.82 < c.y < 0.25 and abs(c.x) < 0.44),             # Dark shaggy hump crest
        (2, lambda c, n: c.z > 1.25 and -1.26 < c.y < -0.58 and abs(c.x) < 0.36),            # Dark fierce brow & neck ruff
        (1, lambda c, n: c.z < 0.20),                                                        # Near-black heavy paws
        (1, lambda c, n: c.y < -1.58 and c.z < 1.12),                                        # Dark broad nose pad
        (1, lambda c, n: c.z > 1.44 and abs(c.x) > 0.19 and c.y < -0.94 and n.y < -0.05),    # Dark inner ears
        (1, lambda c, n: c.y < -1.20 and 1.18 < c.z < 1.33 and 0.10 < abs(c.x) < 0.34 and n.z < -0.10),  # Shadowed eye recess
    ])

    # Add sharp curved low-poly bone claws gripping the ground on all 4 massive paws!
    def add_claws(bm):
        for side in (-1.0, 1.0):
            # Front paws (big menacing swipe claws!)
            for ci, x_off in enumerate((-0.115, -0.038, 0.038, 0.115)):
                cx = side * 0.43 + x_off
                pts = [
                    (cx, -0.82, 0.095),
                    (cx, -0.94, 0.055),
                    (cx, -0.99, 0.012),
                ]
                add_lowpoly_tube_to_mesh(bm, pts, [0.026, 0.019, 0.004], segments=4, mat_index=3)
            # Hind paws
            for ci, x_off in enumerate((-0.105, -0.035, 0.035, 0.105)):
                cx = side * 0.42 + x_off
                pts = [
                    (cx, 0.42, 0.088),
                    (cx, 0.32, 0.048),
                    (cx, 0.27, 0.012),
                ]
                add_lowpoly_tube_to_mesh(bm, pts, [0.022, 0.016, 0.004], segments=4, mat_index=3)

    append_faceted_details(mesh_obj, add_claws)

    # Fierce wild slanted amber-orange eyes tucked tightly beneath the sculpted brow bone!
    add_predator_slit_eyes(
        mesh_obj,
        eye_x_abs=0.185, eye_z=1.248,
        half_len=0.058, half_h=0.027,
        mat_iris_idx=5, mat_dark_idx=4,
        scowl_deg=20.0, pupil_half_w=0.28,
    )

    bones = [
        ("Root",    (0,  0.04, 1.18),   (0, -0.44, 1.24),   None),
        ("Spine_B", (0,  0.04, 1.18),   (0,  0.76, 1.14),   "Root"),
        ("Neck",    (0, -0.48, 1.28),   (0, -1.04, 1.24),   "Root"),
        ("Head",    (0, -1.04, 1.24),   (0, -1.66, 1.00),   "Neck"),
        ("Leg_FL",  ( 0.44, -0.50, 1.02), ( 0.43, -0.66, 0.08), "Root"),
        ("Leg_FR",  (-0.44, -0.50, 1.02), (-0.43, -0.66, 0.08), "Root"),
        ("Leg_BL",  ( 0.44,  0.60, 1.02), ( 0.42,  0.58, 0.08), "Spine_B"),
        ("Leg_BR",  (-0.44,  0.60, 1.02), (-0.42,  0.58, 0.08), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Grizzly_Bear", mesh_obj, bones, col)


# ==============================================================================
# 2. MOUNTAIN GOAT (FACETED LOW-POLY — CREAM WHITE, CURVED BLACK HORNS & HOOVES)
# ==============================================================================

def build_mountain_goat(col):
    mat_body  = make_matte_mat("goat_body",  (0.76, 0.74, 0.69), roughness=0.84)
    mat_dark  = make_matte_mat("goat_dark",  (0.05, 0.048, 0.045), roughness=0.76)
    mat_trim  = make_matte_mat("goat_beard", (0.58, 0.55, 0.50), roughness=0.86)
    mat_eye   = make_matte_mat("mob_eye",    (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_glint = make_matte_mat("mob_glint",  (0.92,  0.90,  0.86),  roughness=0.25, specular=0.60)

    elements = [
        # Compact woolly body + shoulder hump
        ('CAPSULE',   (0.0, -0.26, 0.72), (0.0,  0.38, 0.70), 0.24, 0.22, (0.88, 0.98), False),
        ('ELLIPSOID', (0.0, -0.26, 0.88), (0.18, 0.20, 0.16), (-10, 0, 0), False),
        ('ELLIPSOID', (0.0,  0.56, 0.74), (0.07, 0.10, 0.08), (20, 0, 0), False),  # Tail

        # Upright neck, head, snout & shaggy beard
        ('CAPSULE',   (0.0, -0.32, 0.76), (0.0, -0.64, 0.96), 0.17, 0.13, (0.85, 0.98), False),
        ('ELLIPSOID', (0.0, -0.68, 0.97), (0.13, 0.15, 0.13), (10, 0, 0), False),
        ('CAPSULE',   (0.0, -0.70, 0.95), (0.0, -0.90, 0.88), 0.105, 0.068, (0.86, 0.92), False),
        ('CAPSULE',   (0.0, -0.72, 0.86), (0.0, -0.75, 0.70), 0.075, 0.045, (0.78, 0.95), False),  # Beard
        # Integrated ears
        ('CAPSULE',   (0.09, -0.64, 1.02), (0.18, -0.62, 1.06), 0.042, 0.025, (1.0, 0.65), True),

        # Sturdy mountain legs & hooves
        ('CAPSULE',   (0.14, -0.28, 0.64), (0.13, -0.30, 0.34), 0.105, 0.072, (0.90, 1.02), True),
        ('CAPSULE',   (0.13, -0.30, 0.36), (0.13, -0.31, 0.04), 0.072, 0.060, (0.95, 1.05), True),
        ('BOX',       (0.13, -0.32, 0.02), (0.060, 0.072, 0.05), (0, 0, 0), True),

        ('CAPSULE',   (0.14,  0.34, 0.64), (0.14,  0.42, 0.34), 0.115, 0.072, (0.90, 1.08), True),
        ('CAPSULE',   (0.14,  0.42, 0.36), (0.13,  0.38, 0.04), 0.072, 0.058, (0.95, 1.05), True),
        ('BOX',       (0.13,  0.37, 0.02), (0.058, 0.070, 0.05), (0, 0, 0), True),
    ]

    mesh_obj = build_faceted_body(
        "Mob_Mountain_Goat", elements,
        voxel_size=0.022, smooth_iters=3, target_faces=255,
        flatten_ground=True, col=col,
    )
    for m in (mat_body, mat_dark, mat_trim, mat_eye, mat_glint):
        mesh_obj.data.materials.append(m)

    assign_face_materials(mesh_obj, [
        (1, lambda c, n: c.z < 0.12),                                 # Dark hooves
        (1, lambda c, n: c.y < -0.92),                                # Dark nose tip
        (2, lambda c, n: c.y < -0.64 and c.z < 0.82),                 # Shaggy beard
    ])

    def add_details(bm):
        for side in (-1.0, 1.0):
            # Curved faceted black horns rooted solidly inside the skull
            pts = [
                (side * 0.048, -0.65, 1.02),
                (side * 0.070, -0.61, 1.15),
                (side * 0.098, -0.52, 1.25),
                (side * 0.115, -0.41, 1.27),
            ]
            add_lowpoly_tube_to_mesh(bm, pts, [0.032, 0.025, 0.016, 0.005], segments=5, mat_index=1)

    append_faceted_details(mesh_obj, add_details)
    add_surface_eyes(mesh_obj, target_y=-0.74, target_z=1.00, eye_radius=0.026,
                     mat_eye_idx=3, mat_glint_idx=4, forward_bias=0.25, embed_ratio=0.14)

    bones = [
        ("Root",    (0, 0.05, 0.70),  (0, -0.28, 0.74), None),
        ("Spine_B", (0, 0.05, 0.70),  (0, 0.44, 0.68),  "Root"),
        ("Neck",    (0, -0.32, 0.76), (0, -0.64, 0.94), "Root"),
        ("Head",    (0, -0.64, 0.94), (0, -0.94, 0.89), "Neck"),
        ("Leg_FL",  (0.14, -0.28, 0.60), (0.13, -0.31, 0.05), "Root"),
        ("Leg_FR",  (-0.14, -0.28, 0.60), (-0.13, -0.31, 0.05), "Root"),
        ("Leg_BL",  (0.14, 0.36, 0.60), (0.13, 0.38, 0.05), "Spine_B"),
        ("Leg_BR",  (-0.14, 0.36, 0.60), (-0.13, 0.38, 0.05), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Mountain_Goat", mesh_obj, bones, col)


# ==============================================================================
# SHARED TIGER.STL LOADER -> FIERCE LOW-POLY BIG CATS (SABERTOOTH & LION)
# ==============================================================================

TIGER_STL_PATH = os.path.join(BASE_DIR, "tiger.stl")


def keep_largest_mesh_component(obj):
    """Remove any tiny stray detached islands after Boolean fang removal."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited = set()
    comps = []
    for v in bm.verts:
        if v.index in visited:
            continue
        st = [v]
        comp = []
        while st:
            cur = st.pop()
            if cur.index in visited:
                continue
            visited.add(cur.index)
            comp.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    st.append(ov)
        comps.append(comp)
    if len(comps) > 1:
        comps.sort(key=len, reverse=True)
        to_del = [v for c in comps[1:] for v in c]
        bmesh.ops.delete(bm, geom=to_del, context='VERTS')
    bm.to_mesh(obj.data)
    bm.free()


def add_predator_slit_eyes(mesh_obj, eye_x_abs, eye_z, half_len, half_h, mat_iris_idx, mat_dark_idx,
                           scowl_deg=24.0, pupil_half_w=0.18):
    """
    Raycast directly from front (-Y -> +Y) onto each sculpted eye-socket surface
    so BOTH fierce slanted predator eyes sit 100% flush with zero floating or sad-brow tilt!
    Angle: inner nose-side corner dips sharply LOWER than outer ear-side corner (\\ / scowl!).
    """
    bpy.context.view_layer.update()
    mw = mesh_obj.matrix_world
    mw_inv = mw.inverted()

    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)

    for side in (-1.0, 1.0):
        # Raycast onto skull right under the sculpted angry brow ridge
        origin_w = Vector((side * eye_x_abs, -2.5, eye_z))
        dir_w = Vector((0.0, 1.0, -0.04)).normalized()
        ok, loc_l, norm_l, _ = mesh_obj.ray_cast(mw_inv @ origin_w, (mw_inv.to_3x3() @ dir_w).normalized())
        if not ok:
            loc_l = Vector((side * eye_x_abs, -0.94, eye_z))
            norm_l = Vector((side * 0.35, -0.92, -0.15)).normalized()

        # Build local tangent frame directly on the eye socket face:
        n_out = norm_l.normalized()
        if n_out.y > 0.0:
            n_out = -n_out
        world_in = Vector((-side, 0.0, 0.0))
        t_in = world_in - n_out * world_in.dot(n_out)
        if t_in.length < 1e-4:
            t_in = Vector((-side, 0.0, 0.0))
        else:
            t_in.normalize()
        t_up = n_out.cross(t_in).normalized()
        if t_up.z < 0.0:
            t_up = -t_up

        scowl_rad = math.radians(scowl_deg)
        ax_len = (t_in * math.cos(scowl_rad) - t_up * math.sin(scowl_rad)).normalized()
        ax_h   = (t_in * math.sin(scowl_rad) + t_up * math.cos(scowl_rad)).normalized()

        def add_quad(pts_local, m_idx, lift=0.0):
            verts = []
            for p in pts_local:
                p_try = loc_l + p
                ray_o = p_try + n_out * 0.08
                hit_ok, h_loc, h_norm, _ = mesh_obj.ray_cast(ray_o, -n_out, distance=0.20)
                if hit_ok:
                    # Push along shared outward eye normal n_out so iris/pupil never sink behind frame!
                    snapped = h_loc + n_out * (0.008 + lift)
                else:
                    snapped = loc_l + p + n_out * (0.008 + lift)
                verts.append(bm.verts.new(snapped))
            v0, v1, v2 = verts[0].co, verts[1].co, verts[2].co
            fn = (v1 - v0).cross(v2 - v0)
            if fn.dot(n_out) < 0.0:
                verts.reverse()
            f = bm.faces.new(verts)
            f.material_index = m_idx

        # 1. Dark recessed eyelid / heavy angry brow shadow frame
        p_out = -ax_len * (half_len * 1.15) + ax_h * (half_h * 0.35)
        p_top =  ax_h   * (half_h * 0.98)
        p_in  =  ax_len * (half_len * 1.15) - ax_h * (half_h * 0.15)
        p_bot = -ax_h   * (half_h * 0.95)
        add_quad([p_out, p_top, p_in, p_bot], mat_dark_idx, lift=0.0)

        # 2. Narrow razor-fierce glowing amber predator iris slit inside the shadow!
        i_out = -ax_len * (half_len * 0.86) + ax_h * (half_h * 0.22)
        i_top =  ax_h   * (half_h * 0.58)
        i_in  =  ax_len * (half_len * 0.86) - ax_h * (half_h * 0.10)
        i_bot = -ax_h   * (half_h * 0.58)
        add_quad([i_out, i_top, i_in, i_bot], mat_iris_idx, lift=0.010)

        # 3. Sharp dark pupil sliver centered inside the glowing amber iris!
        pu_l = -ax_len * (half_len * pupil_half_w)
        pu_t =  ax_h   * (half_h * 0.58)
        pu_r =  ax_len * (half_len * pupil_half_w)
        pu_b = -ax_h   * (half_h * 0.58)
        add_quad([pu_l, pu_t, pu_r, pu_b], mat_dark_idx, lift=0.018)

    bm.to_mesh(mesh_obj.data)
    bm.free()
    set_flat_shading(mesh_obj)


def build_cat_mesh_from_stl(name, scale_xyz, col, trim_bobtail=False, remove_fangs=False, dec_ratio=0.0175):
    bpy.ops.wm.stl_import(filepath=TIGER_STL_PATH)
    obj = bpy.context.selected_objects[0]
    obj.name = name
    obj.data.name = name + "_Mesh"
    link_to_collection(obj, col)

    # Stand upright facing -Y (matches every other mob in Primal PS1)
    obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    # Normalize max dimension to 2.20m centered at X=0, Y=0, grounded flush at Z=0
    s_norm = 2.20 / max(obj.dimensions)
    obj.scale = (s_norm, s_norm, s_norm)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    obj.location = (-(min(xs) + max(xs)) * 0.5, -(min(ys) + max(ys)) * 0.5, -min(zs))
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    # Cleanly remove hanging saber fangs for Mountain Lion BEFORE decimating (high-res crisp cut!)
    if remove_fangs:
        for side in (-1.0, 1.0):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 0.112, -1.03, 0.455))
            cutter = bpy.context.active_object
            cutter.scale = (0.128, 0.255, 0.375)
            bpy.ops.object.transform_apply(scale=True)
            b_mod = obj.modifiers.new("CutFang", 'BOOLEAN')
            b_mod.operation = 'DIFFERENCE'
            b_mod.object = cutter
            b_mod.solver = 'EXACT'
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier="CutFang")
            bpy.data.objects.remove(cutter, do_unlink=True)
        keep_largest_mesh_component(obj)

    # Symmetric collapse decimation keeps razor-sharp brow, jaw, claws, & muscles (~850 crisp tris!)
    dec = obj.modifiers.new("Decimate_PS1", 'DECIMATE')
    dec.decimate_type = 'COLLAPSE'
    dec.ratio = dec_ratio
    dec.use_symmetry = True
    dec.symmetry_axis = 'X'
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Decimate_PS1")

    # Silhouette differentiation directly in normalized tiger.stl space:
    if trim_bobtail:
        # Stocky prehistoric Smilodon: broad shoulders + short raised bobtail!
        for v in obj.data.vertices:
            if v.co.y > 0.62:
                dy = v.co.y - 0.62
                v.co.y = 0.62 + dy * 0.30
                v.co.z += dy * 0.42
            if v.co.y < -0.05 and v.co.z > 0.38:
                v.co.x *= 1.07
    else:
        # Sleek fierce Mountain Lion: full long curved tail + slightly broader regal cheekbones/ruff!
        for v in obj.data.vertices:
            if -0.96 < v.co.y < -0.56 and 0.60 < v.co.z < 0.99:
                v.co.x *= 1.09

    obj.data.update()
    # Apply final species scale & re-ground strictly at Z=0
    obj.scale = scale_xyz
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    min_z = min(v.co.z for v in obj.data.vertices)
    if abs(min_z) > 1e-4:
        obj.location.z -= min_z
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    set_flat_shading(obj)
    return obj


# ==============================================================================
# 3. MOUNTAIN LION (FROM TIGER.STL — SLEEK TAWNY COUGAR, LONG TAIL, FIERCE GAZE)
# ==============================================================================

def build_mountain_lion(col):
    mat_body  = make_matte_mat("lion_body",  (0.49, 0.28, 0.11), roughness=0.84, specular=0.14)
    mat_belly = make_matte_mat("lion_belly", (0.68, 0.52, 0.34), roughness=0.86, specular=0.12)
    mat_dark  = make_matte_mat("lion_dark",  (0.06, 0.032, 0.018), roughness=0.82, specular=0.16)
    mat_eye   = make_matte_mat("mob_eye",    (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_amber = make_matte_mat("cat_amber",  (0.95, 0.58, 0.08), roughness=0.15, specular=0.90)
    bsdf_a = mat_amber.node_tree.nodes.get("Principled BSDF")
    if bsdf_a and "Emission Color" in bsdf_a.inputs:
        bsdf_a.inputs["Emission Color"].default_value = (1.0, 0.55, 0.06, 1.0)
        bsdf_a.inputs["Emission Strength"].default_value = 0.85

    sx, sy, sz = (0.98, 1.06, 1.02)
    mesh_obj = build_cat_mesh_from_stl(
        "Mob_Mountain_Lion", (sx, sy, sz), col,
        trim_bobtail=False, remove_fangs=True, dec_ratio=0.0175,
    )
    # Clear any stray empty material slots left by STL import or Boolean cutter!
    mesh_obj.data.materials.clear()
    for m in (mat_body, mat_belly, mat_dark, mat_eye, mat_amber):
        mesh_obj.data.materials.append(m)

    assign_face_materials(mesh_obj, [
        # Pale chest/belly + lower muzzle pads
        (1, lambda c, n: n.z < -0.32 and 0.32 * sz < c.z < 0.72 * sz and -0.62 * sy < c.y < 0.62 * sy),
        (1, lambda c, n: c.y < -0.99 * sy and 0.60 * sz < c.z < 0.78 * sz and abs(c.x) < 0.13 * sx),
        # Dark clawed paws, nose pad, ear tips, dark tail tip & deep shadowed angry eye sockets!
        (2, lambda c, n: c.z < 0.115 * sz),
        (2, lambda c, n: c.y < -1.035 * sy and 0.72 * sz < c.z < 0.805 * sz and abs(c.x) < 0.068 * sx and n.y < -0.25),
        (2, lambda c, n: c.y > 0.94 * sy),
        (2, lambda c, n: c.z > 0.90 * sz and abs(c.x) > 0.12 * sx and -0.86 * sy < c.y < -0.68 * sy),
        (3, lambda c, n: c.y < -0.84 * sy and 0.81 * sz < c.z < 0.875 * sz and 0.055 * sx < abs(c.x) < 0.148 * sx and n.z < -0.10),
    ])

    add_predator_slit_eyes(
        mesh_obj,
        eye_x_abs=0.090 * sx, eye_z=0.848 * sz,
        half_len=0.032 * sx, half_h=0.015 * sz,
        mat_iris_idx=4, mat_dark_idx=3,
    )

    bones = [
        ("Root",    (0.0,  0.02 * sy, 0.64 * sz), (0.0, -0.44 * sy, 0.68 * sz), None),
        ("Spine_B", (0.0,  0.02 * sy, 0.64 * sz), (0.0,  0.54 * sy, 0.62 * sz), "Root"),
        ("Tail",    (0.0,  0.62 * sy, 0.60 * sz), (0.0,  1.10 * sy, 0.28 * sz), "Spine_B"),
        ("Neck",    (0.0, -0.44 * sy, 0.68 * sz), (0.0, -0.78 * sy, 0.78 * sz), "Root"),
        ("Head",    (0.0, -0.78 * sy, 0.78 * sz), (0.0, -1.10 * sy, 0.74 * sz), "Neck"),
        ("Leg_FL",  ( 0.21 * sx, -0.45 * sy, 0.56 * sz), ( 0.21 * sx, -0.50 * sy, 0.05 * sz), "Root"),
        ("Leg_FR",  (-0.21 * sx, -0.45 * sy, 0.56 * sz), (-0.21 * sx, -0.50 * sy, 0.05 * sz), "Root"),
        ("Leg_BL",  ( 0.21 * sx,  0.47 * sy, 0.54 * sz), ( 0.21 * sx,  0.49 * sy, 0.05 * sz), "Spine_B"),
        ("Leg_BR",  (-0.21 * sx,  0.47 * sy, 0.54 * sz), (-0.21 * sx,  0.49 * sy, 0.05 * sz), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Mountain_Lion", mesh_obj, bones, col)


# ==============================================================================
# 4. SABERTOOTH TIGER (FROM TIGER.STL — BULKY SMILODON, FANGS & FIERCE GAZE)
# ==============================================================================

def build_sabertooth(col):
    mat_body   = make_matte_mat("saber_body",   (0.49, 0.21, 0.055), roughness=0.84, specular=0.14)
    mat_stripe = make_matte_mat("saber_stripe", (0.09, 0.036, 0.014), roughness=0.86, specular=0.12)
    mat_belly  = make_matte_mat("saber_belly",  (0.68, 0.50, 0.32), roughness=0.86, specular=0.12)
    mat_dark   = make_matte_mat("saber_dark",   (0.05, 0.024, 0.012), roughness=0.82, specular=0.16)
    mat_ivory  = make_matte_mat("saber_ivory",  (0.88, 0.82, 0.66), roughness=0.42, specular=0.38)
    mat_eye    = make_matte_mat("mob_eye",      (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_amber  = make_matte_mat("cat_amber",    (0.95, 0.58, 0.08), roughness=0.15, specular=0.90)
    bsdf_a = mat_amber.node_tree.nodes.get("Principled BSDF")
    if bsdf_a and "Emission Color" in bsdf_a.inputs:
        bsdf_a.inputs["Emission Color"].default_value = (1.0, 0.55, 0.06, 1.0)
        bsdf_a.inputs["Emission Strength"].default_value = 0.85

    sx, sy, sz = (1.16, 1.08, 1.15)
    mesh_obj = build_cat_mesh_from_stl(
        "Mob_Sabertooth", (sx, sy, sz), col,
        trim_bobtail=True, remove_fangs=False, dec_ratio=0.0175,
    )
    mesh_obj.data.materials.clear()
    for m in (mat_body, mat_stripe, mat_belly, mat_dark, mat_ivory, mat_eye, mat_amber):
        mesh_obj.data.materials.append(m)

    assign_face_materials(mesh_obj, [
        # Clean vertical-diagonal tiger stripes wrapping over shoulders, ribs & rump!
        (1, lambda c, n: c.z > 0.44 * sz and -0.52 * sy < c.y < 0.56 * sy and math.sin((c.y / sy + c.z / sz * 0.40) * 18.0) > 0.58),
        # Warm cream belly & lower muzzle pads
        (2, lambda c, n: n.z < -0.32 and 0.34 * sz < c.z < 0.72 * sz and -0.60 * sy < c.y < 0.58 * sy),
        (2, lambda c, n: c.y < -0.99 * sy and 0.65 * sz < c.z < 0.77 * sz and abs(c.x) < 0.13 * sx),
        # Dark clawed paws, nose bridge tip, dark ear rims & bobtail tip
        (3, lambda c, n: c.z < 0.12 * sz),
        (3, lambda c, n: c.y < -1.07 * sy and 0.72 * sz < c.z < 0.82 * sz and abs(c.x) < 0.065 * sx),
        (3, lambda c, n: c.z > 0.90 * sz and abs(c.x) > 0.12 * sx and -0.86 * sy < c.y < -0.68 * sy),
        (3, lambda c, n: c.y > 0.73 * sy),
        # Iconic ivory-bone curved saber fangs ONLY (leave inner mouth dark/cream!)
        (4, lambda c, n: c.y < -0.91 * sy and c.z < 0.625 * sz and abs(c.x) > 0.048 * sx),
        # Deep shadowed angry eye sockets under the heavy slanted brow ridge!
        (5, lambda c, n: c.y < -0.84 * sy and 0.81 * sz < c.z < 0.875 * sz and 0.055 * sx < abs(c.x) < 0.148 * sx and n.z < -0.10),
    ])

    add_predator_slit_eyes(
        mesh_obj,
        eye_x_abs=0.090 * sx, eye_z=0.848 * sz,
        half_len=0.034 * sx, half_h=0.016 * sz,
        mat_iris_idx=6, mat_dark_idx=5,
    )

    bones = [
        ("Root",    (0.0,  0.02 * sy, 0.66 * sz), (0.0, -0.44 * sy, 0.70 * sz), None),
        ("Spine_B", (0.0,  0.02 * sy, 0.66 * sz), (0.0,  0.54 * sy, 0.62 * sz), "Root"),
        ("Neck",    (0.0, -0.44 * sy, 0.70 * sz), (0.0, -0.78 * sy, 0.80 * sz), "Root"),
        ("Head",    (0.0, -0.78 * sy, 0.80 * sz), (0.0, -1.10 * sy, 0.72 * sz), "Neck"),
        ("Leg_FL",  ( 0.23 * sx, -0.45 * sy, 0.56 * sz), ( 0.22 * sx, -0.50 * sy, 0.05 * sz), "Root"),
        ("Leg_FR",  (-0.23 * sx, -0.45 * sy, 0.56 * sz), (-0.22 * sx, -0.50 * sy, 0.05 * sz), "Root"),
        ("Leg_BL",  ( 0.22 * sx,  0.47 * sy, 0.54 * sz), ( 0.22 * sx,  0.49 * sy, 0.05 * sz), "Spine_B"),
        ("Leg_BR",  (-0.22 * sx,  0.47 * sy, 0.54 * sz), (-0.22 * sx,  0.49 * sy, 0.05 * sz), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Sabertooth", mesh_obj, bones, col)


# ==============================================================================
# 5. WOOLLY RHINO (FACETED LOW-POLY — MASSIVE HUMP + DUAL CURVED HORNS)
# ==============================================================================

def build_woolly_rhino(col):
    mat_body  = make_matte_mat("rhino_body", (0.16, 0.11, 0.08), roughness=0.86)
    mat_dark  = make_matte_mat("rhino_dark", (0.055, 0.038, 0.028), roughness=0.86)
    mat_horn  = make_matte_mat("rhino_horn", (0.44, 0.38, 0.30), roughness=0.60)
    mat_eye   = make_matte_mat("mob_eye",    (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_glint = make_matte_mat("mob_glint",  (0.92,  0.90,  0.86),  roughness=0.25, specular=0.60)

    elements = [
        # Massive armored woolly barrel body + towering shoulder hump
        ('CAPSULE',   (0.0, -0.52, 1.12), (0.0,  0.76, 1.08), 0.62, 0.56, (0.94, 0.98), False),
        ('ELLIPSOID', (0.0, -0.56, 1.52), (0.46, 0.50, 0.36), (-14, 0, 0), False),  # Huge hump
        ('ELLIPSOID', (0.0,  0.84, 1.04), (0.52, 0.40, 0.46), (10, 0, 0), False),

        # Heavy low-slung rhino head & integrated upright ears
        ('CAPSULE',   (0.0, -0.68, 1.14), (0.0, -1.36, 1.02), 0.46, 0.34, (0.86, 0.98), False),
        ('CAPSULE',   (0.0, -1.30, 1.02), (0.0, -1.86, 0.84), 0.32, 0.21, (0.82, 0.92), False),
        ('CAPSULE',   (0.20, -1.24, 1.18), (0.24, -1.22, 1.40), 0.068, 0.036, (0.90, 0.72), True),

        # Pillar legs & broad flat feet
        ('CAPSULE',   (0.36, -0.58, 0.92), (0.35, -0.62, 0.44), 0.26, 0.21, (0.92, 1.02), True),
        ('CAPSULE',   (0.35, -0.62, 0.46), (0.34, -0.64, 0.08), 0.21, 0.19, (0.98, 1.04), True),
        ('BOX',       (0.34, -0.65, 0.04), (0.19, 0.21, 0.08), (0, 0, 0), True),

        ('CAPSULE',   (0.36,  0.72, 0.92), (0.36,  0.80, 0.44), 0.28, 0.20, (0.92, 1.08), True),
        ('CAPSULE',   (0.36,  0.80, 0.46), (0.34,  0.74, 0.08), 0.20, 0.185, (0.98, 1.04), True),
        ('BOX',       (0.34,  0.73, 0.04), (0.185, 0.205, 0.08), (0, 0, 0), True),

        # Integrated short tail
        ('CAPSULE',   (0.0, 1.18, 1.02), (0.0, 1.38, 0.62), 0.068, 0.055, (1.0, 1.0), False),
    ]

    mesh_obj = build_faceted_body(
        "Mob_Rhino", elements,
        voxel_size=0.042, smooth_iters=3, target_faces=310,
        flatten_ground=True, col=col,
    )
    for m in (mat_body, mat_dark, mat_horn, mat_eye, mat_glint):
        mesh_obj.data.materials.append(m)

    assign_face_materials(mesh_obj, [
        (1, lambda c, n: c.z < 0.22),
        (1, lambda c, n: c.y > 1.24 and c.z < 0.90),
    ])

    def add_details(bm):
        # Sweeping front horn + stout rear horn rooted inside skull bridge
        front_horn = [(0.0, -1.84, 0.94), (0.0, -2.04, 1.16), (0.0, -2.14, 1.46), (0.0, -2.06, 1.78), (0.0, -1.94, 1.96)]
        add_lowpoly_tube_to_mesh(bm, front_horn, [0.125, 0.100, 0.075, 0.046, 0.012], segments=6, mat_index=2)
        rear_horn = [(0.0, -1.54, 1.06), (0.0, -1.56, 1.28), (0.0, -1.52, 1.46)]
        add_lowpoly_tube_to_mesh(bm, rear_horn, [0.085, 0.058, 0.014], segments=5, mat_index=2)

    append_faceted_details(mesh_obj, add_details)
    add_surface_eyes(mesh_obj, target_y=-1.46, target_z=1.10, eye_radius=0.044,
                     mat_eye_idx=3, mat_glint_idx=4, forward_bias=0.30, embed_ratio=0.14)

    bones = [
        ("Root",    (0, 0.08, 1.10),  (0, -0.56, 1.16), None),
        ("Spine_B", (0, 0.08, 1.10),  (0, 0.88, 1.08),  "Root"),
        ("Neck",    (0, -0.62, 1.14), (0, -1.30, 1.04), "Root"),
        ("Head",    (0, -1.30, 1.04), (0, -1.96, 0.86), "Neck"),
        ("Leg_FL",  (0.35, -0.60, 0.84), (0.34, -0.65, 0.10), "Root"),
        ("Leg_FR",  (-0.35, -0.60, 0.84), (-0.34, -0.65, 0.10), "Root"),
        ("Leg_BL",  (0.35, 0.74, 0.84), (0.34, 0.73, 0.10), "Spine_B"),
        ("Leg_BR",  (-0.35, 0.74, 0.84), (-0.34, 0.73, 0.10), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Rhino", mesh_obj, bones, col)


# ==============================================================================
# 6. WOOLLY MAMMOTH (FACETED LOW-POLY BOSS — DOMED HEAD, TRUNK & SPIRAL TUSKS)
# ==============================================================================

def build_woolly_mammoth(col):
    mat_body  = make_matte_mat("mammoth_body",  (0.18, 0.075, 0.034), roughness=0.86)
    mat_dark  = make_matte_mat("mammoth_dark",  (0.06, 0.028, 0.014), roughness=0.86)
    mat_ivory = make_matte_mat("mammoth_ivory", (0.84, 0.78, 0.64), roughness=0.48, specular=0.35)
    mat_eye   = make_matte_mat("mob_eye",       (0.012, 0.010, 0.010), roughness=0.18, specular=0.85)
    mat_glint = make_matte_mat("mob_glint",     (0.92,  0.90,  0.86),  roughness=0.25, specular=0.60)

    elements = [
        # Towering sloping woolly mammoth torso & high shoulder peak
        ('CAPSULE',   (0.0, -0.56, 2.02), (0.0,  0.96, 1.62), 0.94, 0.78, (0.94, 1.00), False),
        ('ELLIPSOID', (0.0, -0.58, 2.66), (0.64, 0.68, 0.48), (-16, 0, 0), False),  # High shoulder hump

        # Domed cranium & heavy face + integrated ears
        ('CAPSULE',   (0.0, -0.78, 2.12), (0.0, -1.56, 2.26), 0.72, 0.56, (0.90, 1.02), False),
        ('ELLIPSOID', (0.0, -1.60, 2.64), (0.50, 0.50, 0.56), (6, 0, 0), False),    # Iconic skull dome
        ('ELLIPSOID', (0.0, -1.78, 2.00), (0.44, 0.46, 0.44), (14, 0, 0), False),
        ('CAPSULE',   (0.46, -1.44, 2.34), (0.58, -1.36, 2.12), 0.14, 0.12, (0.60, 1.15), True),

        # Integrated articulated curved trunk (voxel-fused seamlessly to face!)
        ('CAPSULE',   (0.0, -1.86, 2.02), (0.0, -2.18, 1.46), 0.28, 0.21, (1.0, 1.0), False),
        ('CAPSULE',   (0.0, -2.18, 1.46), (0.0, -2.26, 0.86), 0.21, 0.15, (1.0, 1.0), False),
        ('CAPSULE',   (0.0, -2.26, 0.86), (0.0, -2.32, 0.40), 0.15, 0.10, (1.0, 1.0), False),
        ('CAPSULE',   (0.0, -2.32, 0.40), (0.0, -2.50, 0.46), 0.10, 0.075, (1.0, 1.0), False),

        # Thick columnar elephantine legs (ZERO hourglass pinching!)
        ('CAPSULE',   (0.48, -0.64, 1.56), (0.47, -0.68, 0.78), 0.38, 0.31, (0.95, 1.02), True),
        ('CAPSULE',   (0.47, -0.68, 0.80), (0.46, -0.70, 0.10), 0.31, 0.29, (0.98, 1.02), True),
        ('BOX',       (0.46, -0.70, 0.05), (0.29, 0.31, 0.11), (0, 0, 0), True),

        ('CAPSULE',   (0.46,  0.94, 1.38), (0.45,  1.00, 0.70), 0.36, 0.28, (0.95, 1.04), True),
        ('CAPSULE',   (0.45,  1.00, 0.72), (0.44,  0.98, 0.10), 0.28, 0.27, (0.98, 1.02), True),
        ('BOX',       (0.44,  0.98, 0.05), (0.27, 0.29, 0.11), (0, 0, 0), True),

        # Integrated woolly tail
        ('CAPSULE',   (0.0, 1.62, 1.56), (0.0, 1.84, 0.86), 0.09, 0.075, (1.0, 1.0), False),
    ]

    mesh_obj = build_faceted_body(
        "Mob_Mammoth", elements,
        voxel_size=0.058, smooth_iters=3, target_faces=350,
        flatten_ground=True, col=col,
    )
    for m in (mat_body, mat_dark, mat_ivory, mat_eye, mat_glint):
        mesh_obj.data.materials.append(m)

    assign_face_materials(mesh_obj, [
        (1, lambda c, n: c.z < 0.30),
        (1, lambda c, n: c.y > 1.68 and c.z < 1.30),
        (1, lambda c, n: abs(c.x) > 0.50 and -1.62 < c.y < -1.24 and 1.96 < c.z < 2.48),
    ])

    def add_details(bm):
        for side in (-1.0, 1.0):
            # Sweeping spiraled low-poly ivory tusks rooted deep inside face
            tusk_pts = [
                (side * 0.24, -1.82, 1.94),
                (side * 0.45, -2.36, 1.54),
                (side * 0.68, -2.88, 1.40),
                (side * 0.78, -3.24, 1.66),
                (side * 0.62, -3.34, 2.12),
                (side * 0.38, -3.18, 2.54),
            ]
            add_lowpoly_tube_to_mesh(bm, tusk_pts, [0.125, 0.108, 0.090, 0.068, 0.044, 0.012], segments=6, mat_index=2)

    append_faceted_details(mesh_obj, add_details)
    add_surface_eyes(mesh_obj, target_y=-1.80, target_z=2.30, eye_radius=0.062,
                     mat_eye_idx=3, mat_glint_idx=4, forward_bias=0.35, embed_ratio=0.14)

    bones = [
        ("Root",    (0, 0.15, 1.86),  (0, -0.62, 2.06), None),
        ("Spine_B", (0, 0.15, 1.86),  (0, 1.18, 1.60),  "Root"),
        ("Neck",    (0, -0.72, 2.10), (0, -1.58, 2.34), "Root"),
        ("Head",    (0, -1.58, 2.34), (0, -2.10, 2.04), "Neck"),
        ("Trunk",   (0, -1.94, 2.02), (0, -2.42, 0.42), "Head"),
        ("Leg_FL",  (0.47, -0.66, 1.50), (0.46, -0.70, 0.14), "Root"),
        ("Leg_FR",  (-0.47, -0.66, 1.50), (-0.46, -0.70, 0.14), "Root"),
        ("Leg_BL",  (0.45, 0.96, 1.34), (0.44, 0.98, 0.14), "Spine_B"),
        ("Leg_BR",  (-0.45, 0.96, 1.34), (-0.44, 0.98, 0.14), "Spine_B"),
    ]
    return rig_lowpoly_mob("Mob_Mammoth", mesh_obj, bones, col)


# ==============================================================================
# STYLIZED STUDIO SCENE (MATCHED TO Bear_LowPoly(1).blend — MINT CYCLORAMA + GRASS)
# ==============================================================================

def create_lowpoly_grass_tuft(name, location, scale, rot_z, mat_grass, col):
    """Low-poly faceted grass clump matching plant_1..7 in Bear_LowPoly(1).blend."""
    bm = bmesh.new()
    rng = random.Random(int(abs(location[0] * 100 + location[1] * 37)) + 42)
    for i in range(7):
        ang = (2.0 * math.pi * i / 7.0) + rng.uniform(-0.25, 0.25)
        h = rng.uniform(0.32, 0.56) * scale
        lean = rng.uniform(0.10, 0.26) * scale
        w = rng.uniform(0.035, 0.055) * scale
        dx, dy = math.cos(ang), math.sin(ang)
        px, py = -dy * w, dx * w

        v0 = bm.verts.new((px, py, 0.0))
        v1 = bm.verts.new((-px, -py, 0.0))
        v2 = bm.verts.new((dx * lean * 0.45 + px * 0.65, dy * lean * 0.45 + py * 0.65, h * 0.52))
        v3 = bm.verts.new((dx * lean * 0.45 - px * 0.65, dy * lean * 0.45 - py * 0.65, h * 0.52))
        v4 = bm.verts.new((dx * lean, dy * lean, h))
        bm.faces.new((v0, v1, v3, v2))
        bm.faces.new((v2, v3, v4))

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = Euler((0.0, 0.0, rot_z), 'XYZ')
    obj.data.materials.append(mat_grass)
    set_flat_shading(obj)
    col.objects.link(obj)
    return obj


def setup_bear_lowpoly_studio():
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 64

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.58, 0.74, 0.72, 1.0)
        bg.inputs["Strength"].default_value = 0.35

    studio_col = ensure_collection("Studio_Backdrop")

    # Curved studio cyclorama floor + backdrop in soft sage/mint-teal (wide enough for all angles)
    mat_bg = make_matte_mat("background", (0.48, 0.68, 0.65), roughness=0.72, specular=0.08)
    bm = bmesh.new()
    ys = [-24.0, -10.0, 0.0, 6.0, 8.5, 10.5, 12.0, 13.0, 13.5]
    zs = [  0.0,   0.0, 0.0, 0.0, 0.5,  1.8,  4.5,  9.5, 20.0]
    rings = []
    for y, z in zip(ys, zs):
        rings.append([bm.verts.new((-38.0, y, z)), bm.verts.new((38.0, y, z))])
    for i in range(len(rings) - 1):
        f = bm.faces.new((rings[i][0], rings[i][1], rings[i + 1][1], rings[i + 1][0]))
        f.smooth = True
    mesh_bg = bpy.data.meshes.new("Studio_Cyclorama")
    bm.to_mesh(mesh_bg)
    bm.free()
    bg_obj = bpy.data.objects.new("Studio_Cyclorama", mesh_bg)
    bg_obj.data.materials.append(mat_bg)
    studio_col.objects.link(bg_obj)

    # Low-poly grass tufts
    mat_grass = make_matte_mat("grass", (0.28, 0.54, 0.20), roughness=0.68, specular=0.10)
    grass_objs = []
    grass_locs = [
        (1.35, -0.85, 0.0), (-0.15, -1.95, 0.0), (-0.95, -1.10, 0.0),
        (0.65,  1.35, 0.0), (0.75, -1.35, 0.0), (-1.20,  0.35, 0.0), (1.20, 0.45, 0.0),
    ]
    for idx, gloc in enumerate(grass_locs):
        grass_objs.append(create_lowpoly_grass_tuft(f"plant_{idx+1}", gloc, 0.90, idx * 0.9, mat_grass, studio_col))

    # Balanced 3-point stylized studio lighting (preserves deep facet contrast without washing out!)
    def add_area(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name, type='AREA')
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        studio_col.objects.link(lo)
        return lo

    key  = add_area("Area_Key",  (-3.8, -3.2, 4.4), (0, 0, 0.8), 320.0, 2.4, (1.0, 0.96, 0.90))
    fill = add_area("Area_Fill", ( 4.2, -2.5, 2.2), (0, 0, 0.8), 110.0, 3.8, (0.82, 0.93, 1.0))
    rim  = add_area("Area_Rim",  ( 0.8,  4.2, 3.6), (0, 0, 0.9), 180.0, 3.0, (1.0, 0.92, 0.88))

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj
    return studio_col, cam_obj, (key, fill, rim), grass_objs


def aim_camera(cam_obj, location, target, lens=50.0):
    cam_obj.location = Vector(location)
    cam_obj.data.lens = lens
    cam_obj.rotation_euler = (Vector(target) - Vector(location)).to_track_quat('-Z', 'Y').to_euler()


def set_mob_visibility(rig_obj, visible):
    rig_obj.hide_viewport = not visible
    rig_obj.hide_render = not visible
    for ch in rig_obj.children:
        ch.hide_viewport = not visible
        ch.hide_render = not visible


def export_mob_glb(rig_obj, filename):
    orig_loc = rig_obj.location.copy()
    orig_rot = rig_obj.rotation_euler.copy()
    rig_obj.location = (0.0, 0.0, 0.0)
    rig_obj.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()

    bpy.ops.object.select_all(action='DESELECT')
    rig_obj.select_set(True)
    for ch in rig_obj.children:
        ch.select_set(True)
    bpy.context.view_layer.objects.active = rig_obj

    bpy.ops.export_scene.gltf(
        filepath=os.path.join(EXPORT_DIR, filename),
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_skins=True,
    )
    rig_obj.location = orig_loc
    rig_obj.rotation_euler = orig_rot


# ==============================================================================
# MAIN
# ==============================================================================

def main():
    clear_scene()
    mobs_col = ensure_collection("Mobs_Faceted_LowPoly")

    bear    = build_grizzly_bear(mobs_col)
    goat    = build_mountain_goat(mobs_col)
    lion    = build_mountain_lion(mobs_col)
    saber   = build_sabertooth(mobs_col)
    rhino   = build_woolly_rhino(mobs_col)
    mammoth = build_woolly_mammoth(mobs_col)

    all_mobs = [
        (goat,    "mob_mountain_goat.glb"),
        (lion,    "mob_mountain_lion.glb"),
        (saber,   "mob_sabertooth.glb"),
        (bear,    "mob_grizzly_bear.glb"),
        (rhino,   "mob_rhino.glb"),
        (mammoth, "mob_mammoth.glb"),
    ]

    # Log exact polygon counts & connected components for verification
    for rig, fname in all_mobs:
        m = rig.children[0].data
        comps = count_mesh_components(m)
        verts = [v.co for v in m.vertices]
        xs = [v.x for v in verts]; ys = [v.y for v in verts]; zs = [v.z for v in verts]
        print(
            f"Built {rig.name}: verts={len(m.vertices)}, polys={len(m.polygons)}, "
            f"size=({max(xs)-min(xs):.2f}x{max(ys)-min(ys):.2f}x{max(zs)-min(zs):.2f}), "
            f"components={len(comps)} {comps[:5]} -> exporting {fname}"
        )
        export_mob_glb(rig, fname)

    studio_col, cam, lights, grass_objs = setup_bear_lowpoly_studio()
    scene = bpy.context.scene

    # 1. Hero Bear Render (classic 3/4 view matching reference bear + soft sage studio + grass)
    for rig, _ in all_mobs:
        set_mob_visibility(rig, rig == bear)
    bear.location = (0.0, 0.0, 0.0)
    aim_camera(cam, location=(-3.6, -3.8, 1.55), target=(0.0, -0.15, 0.80), lens=50.0)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 1024
    scene.render.filepath = os.path.join(RENDER_DIR, "preview_bear_hero.png")
    bpy.ops.render.render(write_still=True)

    # 2. All 6 Mobs Stylized Studio Lineup
    for rig, _ in all_mobs:
        set_mob_visibility(rig, True)

    goat.location    = (-4.4, -1.6, 0.0)
    lion.location    = (-1.8, -1.6, 0.0)
    saber.location   = ( 1.0, -1.6, 0.0)
    bear.location    = ( 4.0, -1.4, 0.0)
    rhino.location   = (-2.5,  2.8, 0.0)
    mammoth.location = ( 2.5,  3.0, 0.0)

    for rig, _ in all_mobs:
        rig.rotation_euler = Euler((0.0, 0.0, math.radians(-26.0)), 'XYZ')

    lineup_grass = [
        (-5.2, -2.5, 0.0), (-3.0, -2.8, 0.0), (-0.4, -2.6, 0.0),
        ( 2.4, -2.7, 0.0), ( 5.2, -2.3, 0.0), (-4.2,  1.2, 0.0), (0.0, 1.4, 0.0),
    ]
    for g, loc in zip(grass_objs, lineup_grass):
        g.location = loc

    lights[0].location = Vector((-9.0, -10.0, 9.0))
    lights[0].data.energy = 1400.0
    lights[0].data.size = 6.5
    lights[1].location = Vector((10.0, -7.0, 7.0))
    lights[1].data.energy = 550.0
    lights[1].data.size = 9.0
    lights[2].location = Vector((1.5, 10.0, 8.0))
    lights[2].data.energy = 750.0
    lights[2].data.size = 7.0

    aim_camera(cam, location=(-0.1, -14.8, 3.4), target=(0.0, 0.3, 1.05), lens=44.0)
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.filepath = os.path.join(RENDER_DIR, "preview_mobs.png")
    bpy.ops.render.render(write_still=True)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print("DONE! Saved faceted low-poly mobs to:", BLEND_OUT)


if __name__ == "__main__":
    main()
