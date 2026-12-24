import bpy
import bmesh
import math
import os
import random
import shutil
import sys
from mathutils import Vector, Euler, Matrix

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL ENEMY CLASSES + HEAVY WOODEN CLUB + ANIMATIONS
# Inspired by Far Cry Primal Udam Raiders & Udam Heavy Crushers / Chieftains:
#   1. Weapon: Heavy Two-Handed Wooden Club (weapon_heavy_club.glb)
#      - Gnarled hardwood root log studded with jagged flint shards & bone fangs
#      - Leather grip wraps & bone pommel, +Z axis aligned with RightHand +Y!
#   2. Class 1 — Regular Enemy (enemy_warrior_animated.glb)
#      - Same iconic caveman silhouette & Mixamo 25-bone rig as Player_Caveman
#      - Udam Raider outfit: dark charcoal wolf-pelt tunic, shaggy fur shoulder
#        mantle, bone/fang trophy necklace, horned bone browband & war paint
#      - Full humanoid combat animation suite (Idle, Walk, Run, Spear_*, Slash,
#        Attack, Hit_React, Death)
#   3. Class 2 — Tanker Enemy (enemy_tanker_animated.glb)
#      - Towering heavy brute built on the same Mixamo 25-bone rig
#      - Full Far Cry Primal Heavy Armor: horned beast-skull helmet, thick bear-
#        fur cloak/mantle, curved bone-rib cuirass over boiled hide, spiked bone
#        pauldrons, armored waist tassets, forearm bracers & shin greaves
#      - Custom Tanker animations with 2-handed IK on the Heavy Club:
#        Club_Idle (Idle), Club_Walk (Walk), Club_Run (Run),
#        Club_Smash (Attack — overhead raise -> brutal ground slam!),
#        Club_Swing (horizontal bone-crushing cleave), Hit_React, Death
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
SCRIPTS_DIR = os.path.join(BASE_DIR, "scripts")
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import animate_caveman as ac

INPUT_FBX = os.path.join(BASE_DIR, "player_caveman_mixamo.fbx")
SPEAR_GLB = os.path.join(BASE_DIR, "exports", "weapons", "weapon_stone_spear.glb")
KNIFE_GLB = os.path.join(BASE_DIR, "exports", "weapons", "weapon_stone_knife.glb")

CLUB_GLB_OUT = os.path.join(BASE_DIR, "exports", "weapons", "weapon_heavy_club.glb")
CLUB_GODOT_OUT = os.path.join(BASE_DIR, "demo_godot", "assets", "weapons", "weapon_heavy_club.glb")

WARRIOR_GLB_OUT = os.path.join(BASE_DIR, "exports", "characters", "enemy_warrior_animated.glb")
WARRIOR_GODOT_OUT = os.path.join(BASE_DIR, "demo_godot", "assets", "characters", "enemy_warrior_animated.glb")

TANKER_GLB_OUT = os.path.join(BASE_DIR, "exports", "characters", "enemy_tanker_animated.glb")
TANKER_GODOT_OUT = os.path.join(BASE_DIR, "demo_godot", "assets", "characters", "enemy_tanker_animated.glb")

BLEND_OUT = os.path.join(BASE_DIR, "blender", "primal_enemies_animated.blend")
RENDER_DIR = os.path.join(BASE_DIR, "renders")
SHOWCASE_OUT = os.path.join(RENDER_DIR, "preview_enemies_showcase.png")
SMASH_SHEET_OUT = os.path.join(RENDER_DIR, "preview_tanker_smash.png")

for d in (
    os.path.dirname(CLUB_GLB_OUT),
    os.path.dirname(CLUB_GODOT_OUT),
    os.path.dirname(WARRIOR_GLB_OUT),
    os.path.dirname(WARRIOR_GODOT_OUT),
    os.path.dirname(BLEND_OUT),
    RENDER_DIR,
):
    os.makedirs(d, exist_ok=True)

# Bone shortcuts from animate_caveman
H, S0, S1, S2, NK, HD = ac.H, ac.S0, ac.S1, ac.S2, ac.NK, ac.HD
LS, LA, LF, LH = ac.LS, ac.LA, ac.LF, ac.LH
RS, RA, RF, RH = ac.RS, ac.RA, ac.RF, ac.RH
LU, LL, LFT, LT = ac.LU, ac.LL, ac.LFT, ac.LT
RU, RL, RFT, RT = ac.RU, ac.RL, ac.RFT, ac.RT


def clamp01(v):
    return max(0.0, min(1.0, v))


# ==============================================================================
# PS1 PIXEL TEXTURES & MATERIALS (NO CARO CHECKERBOARD!)
# ==============================================================================

def make_ps1_image(name, base_rgb, dark_rgb, light_rgb, pattern="grain", size=64, seed=1):
    if name in bpy.data.images:
        return bpy.data.images[name]
    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    coarse = [[rng.random() for _ in range(16)] for _ in range(16)]

    def sample_c(u, v):
        x0, y0 = int(u) % 16, int(v) % 16
        x1, y1 = (x0 + 1) % 16, (y0 + 1) % 16
        fx, fy = u - math.floor(u), v - math.floor(v)
        return ((coarse[y0][x0] * (1 - fx) + coarse[y0][x1] * fx) * (1 - fy)
                + (coarse[y1][x0] * (1 - fx) + coarse[y1][x1] * fx) * fy)

    for y in range(size):
        for x in range(size):
            u, v = x / size, y / size
            cn = sample_c(u * 16.0, v * 16.0)
            hi = rng.uniform(-0.08, 0.08)

            if pattern == "fur":
                strand = math.sin(u * math.pi * 22.0 + cn * 4.5) * 0.24
                clump = (sample_c(u * 7.0, v * 12.0) - 0.5) * 0.42
                t = clamp01(0.48 + strand + clump + hi)
            elif pattern == "bone":
                grain = math.sin(v * math.pi * 12.0 + cn * 3.0) * 0.14
                crack = -0.25 if abs(cn - 0.5) < 0.025 else 0.0
                t = clamp01(0.56 + (cn - 0.5) * 0.36 + grain + crack + hi * 0.6)
            elif pattern == "leather":
                creases = math.sin((u * 8.0 + v * 6.0) * math.pi + cn * 4.0) * 0.16
                t = clamp01(0.48 + (cn - 0.5) * 0.44 + creases + hi)
            elif pattern == "bark_heavy":
                streak = math.sin(u * math.pi * 18.0 + cn * 3.6) * 0.30
                knot = -0.22 if (cn < 0.22) else 0.0
                t = clamp01(0.48 + streak + knot + (cn - 0.5) * 0.40 + hi)
            elif pattern == "flint":
                ridge = math.sin((u * 11.0 + v * 13.0) * math.pi + cn * 3.2) * 0.28
                t = clamp01(0.55 + ridge + (cn - 0.5) * 0.42 + hi)
            elif pattern == "udam_pelt":
                spot = math.sin(u * math.pi * 5.0 + cn * 2.8) * math.cos(v * math.pi * 5.0 - cn * 2.6)
                t = clamp01(0.18 + hi * 0.5) if spot > 0.38 else clamp01(0.54 + (cn - 0.5) * 0.44 + hi)
            elif pattern == "warpaint":
                stripe = math.sin((v * 7.0 + u * 2.0) * math.pi + cn * 2.5) * 0.32
                t = clamp01(0.52 + stripe + (cn - 0.5) * 0.36 + hi * 0.7)
            else:
                t = clamp01(0.50 + (cn - 0.5) * 0.44 + hi)

            if t < 0.5:
                k = t * 2.0
                r = dark_rgb[0] * (1 - k) + base_rgb[0] * k
                g = dark_rgb[1] * (1 - k) + base_rgb[1] * k
                b = dark_rgb[2] * (1 - k) + base_rgb[2] * k
            else:
                k = (t - 0.5) * 2.0
                r = base_rgb[0] * (1 - k) + light_rgb[0] * k
                g = base_rgb[1] * (1 - k) + light_rgb[1] * k
                b = base_rgb[2] * (1 - k) + light_rgb[2] * k

            idx = (y * size + x) * 4
            pixels[idx]     = clamp01(r)
            pixels[idx + 1] = clamp01(g)
            pixels[idx + 2] = clamp01(b)
            pixels[idx + 3] = 1.0

    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_ps1_mat(name, base_rgb, dark_rgb=None, light_rgb=None, pattern="grain",
                 seed=1, roughness=0.92, specular=0.04, use_vcol=True):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    if dark_rgb is None:
        dark_rgb = tuple(c * 0.56 for c in base_rgb)
    if light_rgb is None:
        light_rgb = tuple(min(1.0, c * 1.32 + 0.03) for c in base_rgb)

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_ps1_image(f"Tex_{name}", base_rgb, dark_rgb, light_rgb, pattern=pattern, size=64, seed=seed)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Closest'
    tex.location = (-540, 240)

    if use_vcol:
        vcol = nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        vcol.location = (-540, 20)
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = 1.0
        mix.location = (-260, 160)
        links.new(tex.outputs["Color"], mix.inputs["A"])
        links.new(vcol.outputs["Color"], mix.inputs["B"])
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    return mat


# ==============================================================================
# LOW-POLY GEOMETRY BUILDERS WITH EXPLICIT BONE-WEIGHT TRACKING
# ==============================================================================

class RiggedMeshBuilder:
    """Builds low-poly PS1 faceted outfit/weapon pieces while recording exact bone weights per vertex!"""

    def __init__(self):
        self.bm = bmesh.new()
        self.vert_weights = {}  # BMVert -> dict[bone_name, weight]

    def _tag_verts(self, verts, weights):
        if weights is None:
            return
        if isinstance(weights, str):
            wdict = {weights: 1.0}
        else:
            wdict = dict(weights)
        for v in verts:
            self.vert_weights[v] = wdict

    def add_tube(self, p0, p1, r0, r1, segs=7, scale_xy=(1.0, 1.0), mat_idx=0, cap_ends=True, weights=None):
        v0, v1 = Vector(p0), Vector(p1)
        axis = v1 - v0
        if axis.length < 1e-5:
            return
        z_dir = axis.normalized()
        ref = Vector((1, 0, 0)) if abs(z_dir.x) < 0.9 else Vector((0, 1, 0))
        y_dir = z_dir.cross(ref).normalized()
        x_dir = y_dir.cross(z_dir).normalized()

        sx, sy = scale_xy
        ring0, ring1 = [], []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            ca, sa = math.cos(a) * sx, math.sin(a) * sy
            ring0.append(self.bm.verts.new(v0 + (x_dir * ca + y_dir * sa) * r0))
            ring1.append(self.bm.verts.new(v1 + (x_dir * ca + y_dir * sa) * r1))

        self._tag_verts(ring0 + ring1, weights)
        for i in range(segs):
            ni = (i + 1) % segs
            f = self.bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
            f.material_index = mat_idx
        if cap_ends:
            if r0 > 1e-4:
                f0 = self.bm.faces.new(list(reversed(ring0)))
                f0.material_index = mat_idx
            if r1 > 1e-4:
                f1 = self.bm.faces.new(ring1)
                f1.material_index = mat_idx

    def add_chain_tube(self, pts, radii, segs=7, scale_xy=(1.0, 1.0), mat_idx=0, cap_ends=True, weights=None, weights_per_pt=None):
        rings = []
        n = len(pts)
        sx, sy = scale_xy
        for i in range(n):
            p = Vector(pts[i])
            r = radii[i]
            if i == 0:
                t = (Vector(pts[1]) - p).normalized()
            elif i == n - 1:
                t = (p - Vector(pts[i - 1])).normalized()
            else:
                t = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
            y_dir = t.cross(ref).normalized()
            x_dir = y_dir.cross(t).normalized()
            ring = []
            for s in range(segs):
                a = 2.0 * math.pi * s / segs
                ring.append(self.bm.verts.new(p + (x_dir * (math.cos(a) * sx) + y_dir * (math.sin(a) * sy)) * r))
            w = weights_per_pt[i] if weights_per_pt is not None else weights
            self._tag_verts(ring, w)
            rings.append(ring)

        for i in range(n - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(segs):
                sn = (s + 1) % segs
                f = self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mat_idx
        if cap_ends:
            f0 = self.bm.faces.new(list(reversed(rings[0])))
            f0.material_index = mat_idx
            f1 = self.bm.faces.new(rings[-1])
            f1.material_index = mat_idx

    def add_ico(self, center, scale_xyz, rot_deg=(0, 0, 0), subdiv=1, jitter=0.0, seed=0, mat_idx=0, weights=None):
        rng = random.Random(seed)
        ret = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=1.0)
        verts = ret["verts"]
        rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
        c = Vector(center)
        for v in verts:
            jx = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
            jy = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
            jz = 1.0 + rng.uniform(-jitter, jitter) if jitter > 0 else 1.0
            p = Vector((v.co.x * scale_xyz[0] * jx, v.co.y * scale_xyz[1] * jy, v.co.z * scale_xyz[2] * jz))
            v.co = rot_m @ p + c
        self._tag_verts(verts, weights)
        vset = set(verts)
        for f in self.bm.faces:
            if all(v in vset for v in f.verts):
                f.material_index = mat_idx

    def add_box(self, center, half_xyz, rot_deg=(0, 0, 0), mat_idx=0, weights=None):
        ret = bmesh.ops.create_cube(self.bm, size=2.0)
        verts = ret["verts"]
        rot_m = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), 'XYZ').to_matrix().to_4x4()
        c = Vector(center)
        for v in verts:
            p = Vector((v.co.x * half_xyz[0], v.co.y * half_xyz[1], v.co.z * half_xyz[2]))
            v.co = rot_m @ p + c
        self._tag_verts(verts, weights)
        vset = set(verts)
        for f in self.bm.faces:
            if all(v in vset for v in f.verts):
                f.material_index = mat_idx

    def add_cone_spike(self, base_pt, tip_pt, radius, segs=5, mat_idx=0, weights=None):
        v0, v1 = Vector(base_pt), Vector(tip_pt)
        axis = v1 - v0
        if axis.length < 1e-5:
            return
        z_dir = axis.normalized()
        ref = Vector((1, 0, 0)) if abs(z_dir.x) < 0.9 else Vector((0, 1, 0))
        y_dir = z_dir.cross(ref).normalized()
        x_dir = y_dir.cross(z_dir).normalized()
        ring = []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            ring.append(self.bm.verts.new(v0 + (x_dir * math.cos(a) + y_dir * math.sin(a)) * radius))
        tip_v = self.bm.verts.new(v1)
        self._tag_verts(ring + [tip_v], weights)
        for i in range(segs):
            ni = (i + 1) % segs
            f = self.bm.faces.new((ring[i], ring[ni], tip_v))
            f.material_index = mat_idx
        fb = self.bm.faces.new(list(reversed(ring)))
        fb.material_index = mat_idx

    def finalize_object(self, name, mats, col, uv_density=2.2, ao_min=0.72, ao_max=1.06, arm_obj=None, template_mesh=None):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.verts.ensure_lookup_table()
        self.bm.faces.ensure_lookup_table()

        uv_layer = self.bm.loops.layers.uv.verify()
        col_layer = self.bm.loops.layers.color.get("Col") or self.bm.loops.layers.color.new("Col")

        zs = [v.co.z for v in self.bm.verts]
        z_min, z_max = (min(zs), max(zs)) if zs else (0.0, 1.0)
        z_span = max(0.05, z_max - z_min)

        # Capture ordered weights by final vertex index BEFORE to_mesh()
        idx_weights = []
        for idx, v in enumerate(self.bm.verts):
            v.index = idx
            idx_weights.append(self.vert_weights.get(v, {}))

        for f in self.bm.faces:
            f.normal_update()
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            up = clamp01(n.z * 0.5 + 0.5)
            for loop in f.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    u, v = co.x * uv_density, co.y * uv_density
                elif ax >= ay:
                    u, v = co.y * uv_density, co.z * uv_density
                else:
                    u, v = co.x * uv_density, co.z * uv_density
                loop[uv_layer].uv = (u, v)
                ht = clamp01((co.z - z_min) / z_span)
                shade = ao_min + (ao_max - ao_min) * (ht * 0.55 + up * 0.45)
                loop[col_layer] = (clamp01(shade * 1.02), clamp01(shade), clamp01(shade * 0.96), 1.0)

        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.validate(verbose=False)
        for p in mesh.polygons:
            p.use_smooth = False

        obj = bpy.data.objects.new(name, mesh)
        col.objects.link(obj)
        for m in mats:
            obj.data.materials.append(m)

        if arm_obj is not None:
            obj.parent = arm_obj
            if template_mesh is not None:
                obj.matrix_local = template_mesh.matrix_local.copy()
            mod = obj.modifiers.new("Armature", 'ARMATURE')
            mod.object = arm_obj

            vgs = {}
            for vi, wdict in enumerate(idx_weights):
                for bname, w in wdict.items():
                    if bname not in vgs:
                        vgs[bname] = obj.vertex_groups.new(name=bname)
                    vgs[bname].add([vi], w, 'REPLACE')

        return obj


# ==============================================================================
# 1. HEAVY WOODEN WAR CLUB (CHÙY GỖ KHỔNG LỒ CHO TANKER!)
#    Origin (0, 0, 0) at right-hand grip, striking head along +Z (~1.58m long)
#    Studded with jagged flint shards, beast teeth & rawhide strapping!
# ==============================================================================

def build_heavy_wooden_club(col):
    m_wood  = make_ps1_mat("PS1_Club_Hardwood", (0.24, 0.14, 0.075), (0.09, 0.05, 0.025), (0.38, 0.24, 0.13), pattern="bark_heavy", seed=801)
    m_wrap  = make_ps1_mat("PS1_Club_Leather",  (0.16, 0.09, 0.055), (0.07, 0.035, 0.02), (0.28, 0.16, 0.095), pattern="leather", seed=802)
    m_flint = make_ps1_mat("PS1_Club_Flint",    (0.46, 0.44, 0.41),  (0.22, 0.21, 0.20),  (0.70, 0.68, 0.63), pattern="flint", seed=803)
    m_bone  = make_ps1_mat("PS1_Club_Bone",     (0.76, 0.71, 0.58),  (0.44, 0.39, 0.30),  (0.92, 0.88, 0.76), pattern="bone", seed=804)

    rb = RiggedMeshBuilder()

    # Main gnarled two-handed hardwood trunk/root shaft:
    # Lower grip (z=-0.30..+0.42) -> thick swelling neck (+0.65) -> massive knobby bludgeon head (+0.85..+1.26)
    club_pts = [
        ( 0.000,  0.000, -0.32),  # Pommel end
        ( 0.005, -0.004, -0.08),  # Lower left-hand/pommel grip
        ( 0.000,  0.000,  0.00),  # Right-hand origin (0,0,0)
        (-0.008,  0.006,  0.26),  # Two-hand front grip zone
        ( 0.006, -0.008,  0.54),  # Thickening throat
        ( 0.014, -0.006,  0.78),  # Lower head flare
        (-0.006,  0.010,  1.02),  # Massive striking crown
        ( 0.004,  0.002,  1.22),  # Heavy blunt top
        ( 0.000,  0.000,  1.28),  # Top bevel
    ]
    club_radii = [0.030, 0.029, 0.031, 0.036, 0.058, 0.108, 0.148, 0.128, 0.072]
    rb.add_chain_tube(club_pts, club_radii, segs=7, scale_xy=(1.06, 0.96), mat_idx=0, cap_ends=True)

    # Organic root-burl lumps on the club head so it reads as a massive uprooted primal club!
    burl_specs = [
        (( 0.09, -0.04, 0.96), (0.078, 0.068, 0.095), (12, -18, 10), 811),
        ((-0.09,  0.05, 1.04), (0.076, 0.072, 0.092), (-8,  15,-14), 812),
        (( 0.02, -0.10, 1.08), (0.070, 0.064, 0.085), (18,   6,  8), 813),
        ((-0.03,  0.10, 0.92), (0.072, 0.066, 0.082), (-14, -8, 12), 814),
    ]
    for pos, scl, rot, sd in burl_specs:
        rb.add_ico(pos, scl, rot_deg=rot, subdiv=1, jitter=0.16, seed=sd, mat_idx=0)

    # Bone pommel cap & heavy leather grip bindings (z=-0.28..+0.36)
    rb.add_ico((0.0, 0.0, -0.33), (0.048, 0.045, 0.036), subdiv=1, jitter=0.10, seed=820, mat_idx=3)
    for zb in (-0.22, -0.12, -0.02, 0.08, 0.18, 0.28):
        rb.add_ico((0.0, 0.0, zb), (0.039, 0.037, 0.022), rot_deg=(10 if zb > 0 else -10, 6, 0), subdiv=1, jitter=0.06, seed=int((zb + 1) * 100), mat_idx=1)

    # Thick rawhide collar straps cinching the throat & head of the club (holds the flint/fang studs!)
    for zc, rc in ((0.64, 0.082), (0.76, 0.114), (0.94, 0.156), (1.10, 0.148)):
        rb.add_ico((0.0, 0.0, zc), (rc * 1.04, rc * 0.98, 0.022), rot_deg=(6, -5, 0), subdiv=1, jitter=0.05, seed=int(zc * 500), mat_idx=1)

    # Jagged embedded flint rock blades & beast-fang spikes jutting from the striking head!
    rng = random.Random(840)
    spike_specs = [
        # (angle_deg, z, len, radius, mat_idx)
        (  15, 0.92, 0.135, 0.034, 2),  # Flint shard
        (  95, 1.06, 0.145, 0.036, 2),
        ( 175, 0.96, 0.130, 0.034, 2),
        ( 255, 1.08, 0.140, 0.035, 2),
        (  55, 1.14, 0.125, 0.026, 3),  # Curved bone fang
        ( 140, 0.86, 0.120, 0.026, 3),
        ( 218, 1.15, 0.128, 0.028, 3),
        ( 310, 0.88, 0.118, 0.026, 3),
    ]
    for ang_d, zs, slen, srad, mi in spike_specs:
        a = math.radians(ang_d)
        ca, sa = math.cos(a), math.sin(a)
        base = Vector((ca * 0.105, sa * 0.105, zs))
        tip = Vector((ca * (0.105 + slen), sa * (0.105 + slen), zs + rng.uniform(-0.025, 0.045)))
        rb.add_cone_spike(base, tip, srad, segs=5, mat_idx=mi)

    # Crown top flint cruncher tooth
    rb.add_cone_spike((0.0, 0.0, 1.22), (0.01, -0.01, 1.36), 0.042, segs=5, mat_idx=2)

    return rb.finalize_object("Weapon_Heavy_Club", [m_wood, m_wrap, m_flint, m_bone], col, uv_density=2.8, ao_min=0.72, ao_max=1.06)


# ==============================================================================
# SHARED MATERIAL PALETTE FOR ENEMIES (UDAM TRIBE INSPIRED!)
# ==============================================================================

def make_enemy_materials():
    return {
        "skin_warrior": make_ps1_mat("PS1_Enemy_Skin",       (0.47, 0.33, 0.25), (0.26, 0.17, 0.12), (0.62, 0.46, 0.36), pattern="grain", seed=701),
        "skin_tanker":  make_ps1_mat("PS1_Tanker_Skin",      (0.45, 0.40, 0.36), (0.24, 0.21, 0.19), (0.62, 0.56, 0.50), pattern="grain", seed=702),
        "pelt_dark":    make_ps1_mat("PS1_Enemy_WolfPelt",   (0.20, 0.17, 0.15), (0.08, 0.07, 0.06), (0.34, 0.30, 0.26), pattern="udam_pelt", seed=703),
        "fur_heavy":    make_ps1_mat("PS1_Enemy_BearFur",    (0.15, 0.12, 0.10), (0.05, 0.04, 0.035),(0.28, 0.23, 0.19), pattern="fur", seed=704),
        "fur_frost":    make_ps1_mat("PS1_Enemy_FurTrim",    (0.32, 0.29, 0.26), (0.14, 0.12, 0.11), (0.50, 0.46, 0.41), pattern="fur", seed=705),
        "bone":         make_ps1_mat("PS1_Enemy_Bone",       (0.76, 0.71, 0.59), (0.44, 0.39, 0.30), (0.93, 0.89, 0.78), pattern="bone", seed=706),
        "bone_dark":    make_ps1_mat("PS1_Enemy_Horn",       (0.54, 0.46, 0.35), (0.24, 0.19, 0.14), (0.76, 0.67, 0.52), pattern="bone", seed=707),
        "leather_arm":  make_ps1_mat("PS1_Enemy_HideArmor",  (0.22, 0.13, 0.08), (0.09, 0.05, 0.03), (0.36, 0.22, 0.13), pattern="leather", seed=708),
        "warpaint_red": make_ps1_mat("PS1_Enemy_WarPaint",   (0.52, 0.11, 0.08), (0.26, 0.04, 0.03), (0.72, 0.20, 0.14), pattern="warpaint", seed=709),
        "socket_dark":  make_ps1_mat("PS1_Enemy_Socket",     (0.03, 0.025, 0.025),(0.01,0.01,0.01),  (0.06, 0.05, 0.05), roughness=0.95, use_vcol=False),
    }


def retint_base_caveman_mesh(mesh_obj, skin_mat, pelt_mat, trim_mat):
    """Replace player's warm orange tunic/skin slots with hostile Udam tribe palette!"""
    for i, m in enumerate(mesh_obj.data.materials):
        if not m:
            continue
        if "Skin" in m.name and "Detail" not in m.name:
            mesh_obj.data.materials[i] = skin_mat
        elif "Pelt" in m.name:
            mesh_obj.data.materials[i] = pelt_mat
        elif "Trim" in m.name:
            mesh_obj.data.materials[i] = trim_mat


def tuck_crown_hair_for_helmet(mesh_obj):
    """Tuck top vertical hair spikes neatly inside skull helmet so they never poke through the bone dome,
    while keeping the wild rear/shoulder mane peeking out underneath!"""
    hair_verts = set()
    for p in mesh_obj.data.polygons:
        if p.material_index == 1:  # PS1_Caveman_Hair
            for vi in p.vertices:
                hair_verts.add(vi)
    for vi in hair_verts:
        v = mesh_obj.data.vertices[vi]
        co = v.co
        # Pull crown top spikes (z > 1.70) down/inward beneath the helmet cranium
        if co.z > 1.70:
            v.co.z = 1.66 + (co.z - 1.70) * 0.22
            v.co.x *= 0.62
            v.co.y = co.y * 0.72 + 0.02
        # Tuck high side-temple flares slightly so the curved helmet horns own the silhouette
        elif co.z > 1.54 and abs(co.x) > 0.17:
            v.co.x *= 0.68
            v.co.z -= 0.05


def bulk_up_tanker_body(mesh_obj):
    """Subtly thicken torso, shoulders & upper limbs in place so the Tanker reads as a broad Neanderthal brute!"""
    for v in mesh_obj.data.vertices:
        co = v.co
        # Broaden chest, ribcage & shoulders (z = 0.90..1.48)
        if 0.88 <= co.z <= 1.48 and abs(co.x) < 0.34:
            t = clamp01((co.z - 0.88) / 0.55)
            v.co.x *= (1.08 + 0.12 * t)
            v.co.y *= (1.10 + 0.10 * t)
        # Thicken thighs/calves slightly for a wider grounded stance
        elif co.z < 0.88 and co.z > 0.06:
            cx = 0.14 if co.x > 0 else -0.14
            v.co.x = cx + (co.x - cx) * 1.14
            v.co.y *= 1.12


# ==============================================================================
# 2. CLASS 1 OUTFIT: REGULAR ENEMY (UDAM PRIMAL RAIDER)
#    Same caveman silhouette + dark wolf-fur mantle, bone necklace, browband
# ==============================================================================

def build_warrior_outfit(arm, base_mesh, emats, col):
    # Materials: 0=fur_heavy, 1=fur_frost, 2=bone, 3=bone_dark, 4=leather_arm, 5=warpaint_red
    mats = [emats["fur_heavy"], emats["fur_frost"], emats["bone"], emats["bone_dark"], emats["leather_arm"], emats["warpaint_red"]]
    rb = RiggedMeshBuilder()

    # 1. Shaggy dark wolf-fur shoulder mantle draping across upper chest & back
    rb.add_ico(( 0.00,  0.04, 1.37), (0.28, 0.19, 0.085), rot_deg=(8, 0, 0), subdiv=1, jitter=0.14, seed=901, mat_idx=0, weights=S2)
    rb.add_ico((-0.20,  0.02, 1.38), (0.12, 0.13, 0.075), rot_deg=(0, 14, 0), subdiv=1, jitter=0.15, seed=902, mat_idx=1, weights={S2: 0.55, RS: 0.45})
    rb.add_ico(( 0.20,  0.02, 1.38), (0.12, 0.13, 0.075), rot_deg=(0,-14, 0), subdiv=1, jitter=0.15, seed=903, mat_idx=1, weights={S2: 0.55, LS: 0.45})
    # Short jagged wolf-pelt back cape hanging behind shoulders
    rb.add_box((0.0, 0.165, 1.20), (0.20, 0.028, 0.18), rot_deg=(10, 0, 0), mat_idx=0, weights={S2: 0.65, S1: 0.35})
    rb.add_box((0.0, 0.190, 1.00), (0.17, 0.024, 0.12), rot_deg=(12, 0, 0), mat_idx=0, weights={S1: 0.55, S0: 0.45})

    # 2. Bone & beast-fang trophy necklace across bare chest
    for i in range(7):
        ang = math.radians(-58 + i * 19.3)
        px = math.sin(ang) * 0.135
        py = -math.cos(ang) * 0.130 - 0.025
        pz = 1.335 - abs(math.cos(ang)) * 0.045
        rb.add_cone_spike((px, py, pz + 0.025), (px * 1.12, py - 0.028, pz - 0.042), 0.015, segs=4, mat_idx=2, weights=S2)

    # 3. Sleek crimson tribal war-paint streaks flush across brow & bare left chest
    rb.add_box((0.0, -0.149, 1.696), (0.095, 0.006, 0.012), mat_idx=5, weights=HD)
    rb.add_box((0.090, -0.138, 1.285), (0.056, 0.005, 0.010), rot_deg=(0, 0, -18), mat_idx=5, weights=S2)
    rb.add_box((0.086, -0.138, 1.250), (0.048, 0.005, 0.009), rot_deg=(0, 0, -18), mat_idx=5, weights=S2)

    # 4. Leather & small bone-horn browband across forehead (keeps iconic spiky caveman hair!)
    rb.add_tube((0.0, -0.01, 1.72), (0.0, -0.01, 1.76), 0.158, 0.155, segs=10, scale_xy=(1.02, 1.06), mat_idx=4, cap_ends=False, weights=HD)
    rb.add_ico((0.0, -0.160, 1.74), (0.042, 0.025, 0.032), subdiv=1, jitter=0.10, seed=910, mat_idx=2, weights=HD)
    for side in (-1.0, 1.0):
        rb.add_chain_tube(
            [(side * 0.08, -0.14, 1.74), (side * 0.18, -0.17, 1.79), (side * 0.24, -0.14, 1.87)],
            [0.022, 0.015, 0.005], segs=5, mat_idx=3, cap_ends=True, weights=HD
        )

    # 5. Leather war-belt with small bone buckle & strapped forearm cuffs
    rb.add_ico((0.0, -0.162, 0.975), (0.055, 0.028, 0.045), subdiv=1, jitter=0.10, seed=915, mat_idx=2, weights=H)
    for side, fa_b in ((-1.0, RF), (1.0, LF)):
        rb.add_tube((side * 0.44, 0.00, 1.09), (side * 0.54, -0.025, 0.98), 0.066, 0.058, segs=6, mat_idx=4, weights=fa_b)

    return rb.finalize_object("Enemy_Warrior_Gear", mats, col, uv_density=2.6, arm_obj=arm, template_mesh=base_mesh)


# ==============================================================================
# 3. CLASS 2 OUTFIT: TANKER ENEMY (UDAM HEAVY CRUSHER / CHIEFTAIN)
#    Full Far Cry Primal Heavy Armor: Horned Beast Skull Helmet, Thick Bear-Fur
#    Cloak, Curved Bone-Rib Cuirass, Spiked Bone Pauldrons, Tassets & Greaves!
# ==============================================================================

def build_tanker_armor(arm, base_mesh, emats, col):
    # Materials:
    # 0=fur_heavy, 1=fur_frost, 2=bone, 3=bone_dark, 4=leather_arm, 5=warpaint_red, 6=socket_dark
    mats = [
        emats["fur_heavy"], emats["fur_frost"], emats["bone"],
        emats["bone_dark"], emats["leather_arm"], emats["warpaint_red"], emats["socket_dark"],
    ]
    rb = RiggedMeshBuilder()

    # --------------------------------------------------------------------------
    # A. HORNED BEAST-SKULL HELMET (MŨ XƯƠNG SỌ THÚ CÓ SỪNG!) — 100% Head
    # --------------------------------------------------------------------------
    # Heavy ivory cranium dome covering skull & brow
    rb.add_ico((0.0, 0.00, 1.71), (0.175, 0.185, 0.165), subdiv=1, jitter=0.08, seed=1001, mat_idx=2, weights=HD)
    # Protruding beast-skull brow & snout visor hanging over upper face
    rb.add_box((0.0, -0.155, 1.715), (0.145, 0.060, 0.048), rot_deg=(12, 0, 0), mat_idx=2, weights=HD)
    rb.add_box((0.0, -0.175, 1.650), (0.042, 0.046, 0.052), rot_deg=(-8, 0, 0), mat_idx=2, weights=HD)  # Nasal bridge
    # Dark hollow beast-skull eye sockets & crimson war-stripe on cranium
    for side in (-1.0, 1.0):
        rb.add_ico((side * 0.072, -0.165, 1.685), (0.042, 0.028, 0.032), subdiv=1, mat_idx=6, weights=HD)
        # Heavy bone cheek/jaw guards framing the fierce snarling mouth!
        rb.add_box((side * 0.145, -0.075, 1.585), (0.036, 0.075, 0.095), rot_deg=(6, side * 12, side * -10), mat_idx=2, weights=HD)
        rb.add_cone_spike((side * 0.130, -0.145, 1.565), (side * 0.105, -0.185, 1.505), 0.022, segs=4, mat_idx=2, weights=HD)  # Jaw fang!
    rb.add_box((0.0, -0.162, 1.775), (0.024, 0.035, 0.070), rot_deg=(28, 0, 0), mat_idx=5, weights=HD)  # Red chieftain crest stripe
    # Rear skull ridge crest
    rb.add_box((0.0, 0.085, 1.815), (0.042, 0.125, 0.048), rot_deg=(-22, 0, 0), mat_idx=2, weights=HD)

    # TWO MASSIVE CURVED BEAST HORNS / TUSKS sweeping outward & upward from skull helmet!
    for side in (-1.0, 1.0):
        horn_pts = [
            (side * 0.135, -0.04, 1.74),
            (side * 0.255, -0.09, 1.78),
            (side * 0.350, -0.14, 1.87),
            (side * 0.365, -0.18, 2.02),
            (side * 0.320, -0.20, 2.13),
        ]
        horn_r = [0.052, 0.044, 0.034, 0.022, 0.008]
        rb.add_chain_tube(horn_pts, horn_r, segs=6, mat_idx=3, cap_ends=True, weights=HD)
        # Leather lashings anchoring horn base to skull
        rb.add_ico((side * 0.155, -0.05, 1.745), (0.042, 0.056, 0.056), subdiv=1, jitter=0.06, seed=1010 + int(side), mat_idx=4, weights=HD)

    # --------------------------------------------------------------------------
    # B. THICK BEAR-FUR MANTLE & CLOAK (ÁO LÔNG THÚ DÀY!)
    # --------------------------------------------------------------------------
    # Thick bulky fur collar around neck & upper trapezius (iconic Udam Heavy silhouette!)
    rb.add_ico(( 0.00,  0.035, 1.435), (0.34, 0.23, 0.105), rot_deg=(6, 0, 0), subdiv=1, jitter=0.16, seed=1020, mat_idx=0, weights=S2)
    rb.add_ico((-0.24,  0.020, 1.445), (0.14, 0.16, 0.105), rot_deg=(0, 12, 0), subdiv=1, jitter=0.18, seed=1021, mat_idx=1, weights={S2: 0.65, RS: 0.35})
    rb.add_ico(( 0.24,  0.020, 1.445), (0.14, 0.16, 0.105), rot_deg=(0,-12, 0), subdiv=1, jitter=0.18, seed=1022, mat_idx=1, weights={S2: 0.65, LS: 0.35})
    # Layered bear-pelt back cloak descending to back of thighs
    rb.add_box((0.0, 0.195, 1.24), (0.27, 0.042, 0.20), rot_deg=(10, 0, 0), mat_idx=0, weights={S2: 0.70, S1: 0.30})
    rb.add_box((0.0, 0.230, 0.96), (0.25, 0.036, 0.17), rot_deg=(12, 0, 0), mat_idx=0, weights={S1: 0.45, S0: 0.35, H: 0.20})
    rb.add_box((0.0, 0.265, 0.68), (0.23, 0.030, 0.15), rot_deg=(14, 0, 0), mat_idx=1, weights=H)

    # --------------------------------------------------------------------------
    # C. BONE-RIB & BOILED-HIDE CHEST CUIRASS (ÁO GIÁP XƯƠNG SƯỜN & DA THÚ!)
    # --------------------------------------------------------------------------
    # Thick boiled dark leather cuirass shell wrapping chest & stomach
    rb.add_chain_tube(
        [(0.0, -0.005, 0.96), (0.0, -0.005, 1.14), (0.0, -0.005, 1.32), (0.0, 0.00, 1.40)],
        [0.215, 0.232, 0.255, 0.230],
        segs=10, scale_xy=(1.12, 0.78), mat_idx=4, cap_ends=True,
        weights_per_pt=[H, S0, S1, S2]
    )
    # 4 pairs of curved pale ivory RIBCAGE ARMOR PLATES strapped across front chest!
    for idx_r, (zr, wr, dr) in enumerate(((1.33, 0.22, 0.195), (1.25, 0.23, 0.202), (1.17, 0.215, 0.192), (1.09, 0.195, 0.182))):
        bw = S2 if idx_r < 2 else S1
        for side in (-1.0, 1.0):
            rib_pts = [
                (side * 0.032, -dr,        zr),
                (side * (wr * 0.58), -dr * 0.88, zr + 0.012),
                (side * wr,          -dr * 0.42, zr + 0.022),
                (side * (wr * 1.04),  0.04,      zr + 0.020),
            ]
            rb.add_chain_tube(rib_pts, [0.024, 0.022, 0.020, 0.016], segs=5, scale_xy=(1.0, 0.72), mat_idx=2, cap_ends=True, weights=bw)
    # Central sternum bone crest plate + crossed leather harness straps
    rb.add_box((0.0, -0.202, 1.23), (0.042, 0.024, 0.145), rot_deg=(4, 0, 0), mat_idx=2, weights={S2: 0.60, S1: 0.40})
    rb.add_ico((0.0, -0.215, 1.29), (0.036, 0.018, 0.042), subdiv=1, mat_idx=5, weights=S2)  # Red war mark on sternum!
    for side in (-1.0, 1.0):
        rb.add_tube((side * 0.16, -0.16, 1.39), (-side * 0.16, -0.17, 1.02), 0.024, 0.024, segs=4, mat_idx=4, weights={S2: 0.5, S1: 0.5})

    # --------------------------------------------------------------------------
    # D. MASSIVE LAYERED BONE & HIDE PAULDRONS (GIÁP VAI CÓ GAI XƯƠNG!)
    # --------------------------------------------------------------------------
    for side, arm_b, sh_b in ((-1.0, RA, RS), (1.0, LA, LS)):
        pw = {arm_b: 0.65, sh_b: 0.35}
        # Thick domed dark-leather pauldron base
        rb.add_ico((side * 0.305, 0.00, 1.365), (0.145, 0.150, 0.115), rot_deg=(0, side * -18, 0), subdiv=1, jitter=0.07, seed=1030 + int(side), mat_idx=4, weights=pw)
        # Overlapping curved ivory bone armor plates on top of pauldron
        rb.add_ico((side * 0.325, -0.01, 1.405), (0.130, 0.135, 0.068), rot_deg=(6, side * -24, 0), subdiv=1, jitter=0.06, seed=1035 + int(side), mat_idx=2, weights=pw)
        rb.add_ico((side * 0.365,  0.00, 1.310), (0.095, 0.118, 0.062), rot_deg=(0, side * -38, 0), subdiv=1, jitter=0.06, seed=1040 + int(side), mat_idx=2, weights=arm_b)
        # Two menacing bone spikes jutting upward-outward from each shoulder guard!
        rb.add_cone_spike((side * 0.32, -0.03, 1.44), (side * 0.43, -0.06, 1.56), 0.030, segs=5, mat_idx=3, weights=pw)
        rb.add_cone_spike((side * 0.33,  0.05, 1.43), (side * 0.44,  0.09, 1.53), 0.026, segs=5, mat_idx=3, weights=pw)

    # --------------------------------------------------------------------------
    # E. ARMORED WAIST BELT, BONE TASSETS, BRACERS & SHIN GREAVES
    # --------------------------------------------------------------------------
    # Heavy studded leather war belt + skull trophy buckle
    rb.add_tube((0.0, 0.0, 0.90), (0.0, 0.0, 1.01), 0.255, 0.245, segs=10, scale_xy=(1.08, 0.78), mat_idx=4, cap_ends=False, weights=H)
    rb.add_ico((0.0, -0.205, 0.955), (0.082, 0.044, 0.072), subdiv=1, jitter=0.08, seed=1050, mat_idx=2, weights=H)
    rb.add_ico((-0.028, -0.238, 0.968), (0.016, 0.014, 0.016), subdiv=0, mat_idx=6, weights=H)
    rb.add_ico(( 0.028, -0.238, 0.968), (0.016, 0.014, 0.016), subdiv=0, mat_idx=6, weights=H)

    # Hanging armored hide & bone-slab waist tassets protecting hips & upper thighs
    tasset_specs = [
        ( 0.00, -0.195, 0.77, (0.075, 0.024, 0.135), ( 8,  0,  0), H),
        (-0.18, -0.135, 0.78, (0.072, 0.024, 0.130), ( 6, 14, 28), {H: 0.65, RU: 0.35}),
        ( 0.18, -0.135, 0.78, (0.072, 0.024, 0.130), ( 6,-14,-28), {H: 0.65, LU: 0.35}),
        (-0.24,  0.000, 0.79, (0.028, 0.082, 0.125), ( 0, 12,  0), {H: 0.60, RU: 0.40}),
        ( 0.24,  0.000, 0.79, (0.028, 0.082, 0.125), ( 0,-12,  0), {H: 0.60, LU: 0.40}),
    ]
    for tx, ty, tz, half_s, rot_d, tw in tasset_specs:
        rb.add_box((tx, ty, tz), half_s, rot_deg=rot_d, mat_idx=4, weights=tw)
        rb.add_box((tx * 1.05, ty * 1.06, tz - 0.01), (half_s[0] * 0.78, half_s[1] * 1.15, half_s[2] * 0.72), rot_deg=rot_d, mat_idx=2, weights=tw)

    # Heavy forearm bracers with bone splint plates (Left & Right)
    for side, fa_b in ((-1.0, RF), (1.0, LF)):
        rb.add_tube((side * 0.41, 0.01, 1.13), (side * 0.54, -0.025, 0.98), 0.080, 0.070, segs=6, mat_idx=4, weights=fa_b)
        rb.add_box((side * 0.475, -0.065, 1.055), (0.068, 0.022, 0.042), rot_deg=(12, side * -38, 12), mat_idx=2, weights=fa_b)
        rb.add_cone_spike((side * 0.46, 0.045, 1.08), (side * 0.50, 0.095, 1.12), 0.020, segs=4, mat_idx=3, weights=fa_b)

    # Armored shin greaves + bone kneecap plates (Left & Right legs)
    for side, leg_b, up_b in ((-1.0, RL, RU), (1.0, LL, LU)):
        # Bone kneecap guard
        rb.add_ico((side * 0.145, -0.095, 0.455), (0.068, 0.045, 0.068), subdiv=1, jitter=0.06, seed=1060 + int(side), mat_idx=2, weights={leg_b: 0.70, up_b: 0.30})
        # Leather shin wrap + front bone shin plate
        rb.add_tube((side * 0.145, -0.015, 0.41), (side * 0.145, 0.005, 0.11), 0.082, 0.072, segs=6, mat_idx=4, weights=leg_b)
        rb.add_box((side * 0.145, -0.078, 0.26), (0.048, 0.026, 0.125), rot_deg=(-4, 0, 0), mat_idx=2, weights=leg_b)

    return rb.finalize_object("Enemy_Tanker_Armor", mats, col, uv_density=2.4, arm_obj=arm, template_mesh=base_mesh)


# ==============================================================================
# 4. TANKER HEAVY CLUB ANIMATION SUITE (30 FPS, EXACT TWO-HANDED IK!)
#    RightHand +Y == Club shaft +Z -> Godot BoneAttachment3D uses rot=(0,0,0)!
# ==============================================================================

def make_tanker_animations(arm):
    actions = []
    IB = ac.IDLE_BASE

    # Base heavy brute club ready stance (Right hand carries massive club proudly out to the right,
    # Left armored fist clenched at his left side — zero chest clipping, full helmet & ribcage visibility!)
    CLUB_READY_DIR = Vector((-0.28, -0.44, 0.85)).normalized()
    CLUB_IDLE_BASE = ac.compose_pose(IB, {
        "hips_loc": (0.0, 0.0, -0.05),
        H:  (5, 0, -8),
        S0: (6, 0,  4),
        S1: (6, 0,  5),
        S2: (4, 0,  5),
        NK: (-5, 0, 2),
        HD: (-6, 0, 2),
        "ik_r": (Vector((-0.34, -0.22, 0.98)), Vector((-0.82, 0.45, -0.35)), CLUB_READY_DIR),
        "ik_l": (Vector(( 0.38, -0.14, 0.94)), Vector(( 0.85, 0.35, -0.40))),
        LU: (-14,  6, 0), LL: (24, 0, 0), LFT: (-10, 0, 0),
        RU: (  4, -6, 0), RL: (16, 0, 0), RFT: (-14, 0, 0),
    })

    # 1. Club_Idle (60f loop) & Idle alias
    ci_in = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, 0.0, -0.025),
        S1: (3, 0, 7), S2: (1, 0, 8), HD: (-8, 0, 6),
        "ik_r": (Vector((-0.35, -0.23, 1.02)), Vector((-0.82, 0.45, -0.35)), Vector((-0.24, -0.40, 0.88)).normalized()),
        "ik_l": (Vector(( 0.39, -0.16, 0.97)), Vector(( 0.85, 0.35, -0.40))),
        LL: (20, 0, 0), RL: (13, 0, 0),
    })
    ci_out = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, 0.0, -0.070),
        S1: (8, 0, 3), S2: (7, 0, 3), HD: (-4, 0, -6),
        "ik_r": (Vector((-0.33, -0.21, 0.94)), Vector((-0.82, 0.45, -0.35)), Vector((-0.32, -0.48, 0.81)).normalized()),
        "ik_l": (Vector(( 0.37, -0.12, 0.91)), Vector(( 0.85, 0.35, -0.40))),
        LL: (28, 0, 0), RL: (20, 0, 0),
    })
    club_idle_keys = [(1, CLUB_IDLE_BASE), (16, ci_in), (31, CLUB_IDLE_BASE), (46, ci_out), (60, CLUB_IDLE_BASE)]
    actions.append(ac.build_action(arm, "Club_Idle", club_idle_keys))
    actions.append(ac.build_action(arm, "Idle", club_idle_keys))

    # 2. Club_Walk (36f loop) & Walk alias: Heavy lumbering brute march carrying giant club
    def with_heavy_club(base_p, dx_r, dy_r, dz_r, cdir, dy_l=0.0):
        return ac.compose_pose(base_p, {
            "ik_r": (Vector((-0.34 + dx_r, -0.22 + dy_r, 0.98 + dz_r)), Vector((-0.82, 0.45, -0.35)), Vector(cdir).normalized()),
            "ik_l": (Vector(( 0.38, -0.14 + dy_l, 0.94 + dz_r * 0.5)), Vector(( 0.85, 0.35, -0.40))),
        })

    tw_cl = {
        "hips_loc": (0.0, 0.0, -0.065),
        H: (7, 4, -8), S0: (9, 0, 5), S1: (8, 0, 7), S2: (6, 0, 9), NK: (-7, 0, -4), HD: (-8, 0, -5),
        LU: (-24, 5, 0), LL: (14, 0, 0), LFT: (-10, 0, 0),
        RU: ( 18,-5, 0), RL: (22, 0, 0), RFT: ( 18, 0, 0),
    }
    tw_pl = {
        "hips_loc": (0.0, 0.0, -0.015),
        H: (5, -2, 0), S0: (8, 0, 2), S1: (7, 0, 2), S2: (5, 0, 2), NK: (-6, 0, 0), HD: (-7, 0, 0),
        LU: ( -6, 4, 0), LL: (12, 0, 0), LFT: (-4, 0, 0),
        RU: (-18,-4, 0), RL: (40, 0, 0), RFT: (-8, 0, 0),
    }
    tw_cr = {
        "hips_loc": (0.0, 0.0, -0.065),
        H: (7, -4, 8), S0: (9, 0, -3), S1: (8, 0, -5), S2: (6, 0, -6), NK: (-7, 0, 4), HD: (-8, 0, 5),
        LU: ( 18, 5, 0), LL: (22, 0, 0), LFT: ( 18, 0, 0),
        RU: (-24,-5, 0), RL: (14, 0, 0), RFT: (-10, 0, 0),
    }
    tw_pr = {
        "hips_loc": (0.0, 0.0, -0.015),
        H: (5, 2, 0), S0: (8, 0, 2), S1: (7, 0, 2), S2: (5, 0, 2), NK: (-6, 0, 0), HD: (-7, 0, 0),
        LU: (-18, 4, 0), LL: (40, 0, 0), LFT: (-8, 0, 0),
        RU: ( -6,-4, 0), RL: (12, 0, 0), RFT: (-4, 0, 0),
    }
    club_walk_keys = [
        (1,  with_heavy_club(tw_cl, -0.02, -0.03, -0.03, (-0.36, -0.46, 0.81))),
        (10, with_heavy_club(tw_pl,  0.00,  0.00,  0.03, (-0.32, -0.40, 0.86))),
        (19, with_heavy_club(tw_cr,  0.02,  0.02, -0.03, (-0.30, -0.48, 0.82))),
        (28, with_heavy_club(tw_pr,  0.00,  0.00,  0.03, (-0.32, -0.40, 0.86))),
        (37, with_heavy_club(tw_cl, -0.02, -0.03, -0.03, (-0.36, -0.46, 0.81))),
    ]
    actions.append(ac.build_action(arm, "Club_Walk", club_walk_keys, end_frame=36))
    actions.append(ac.build_action(arm, "Walk", club_walk_keys, end_frame=36))

    # 3. Club_Run (24f loop) & Run alias: Heavy charging stomp leaning forward with club ready to smash!
    tr_sl = {
        "hips_loc": (0.0, 0.0, -0.02),
        H: (14, 4, -10), S0: (16, 0, 6), S1: (15, 0, 8), S2: (12, 0, 10), NK: (-16, 0, -6), HD: (-18, 0, -6),
        LU: (-46, 4, 0), LL: (28, 0, 0), LFT: (-10, 0, 0),
        RU: ( 34,-4, 0), RL: (52, 0, 0), RFT: ( 24, 0, 0),
    }
    tr_ml = {
        "hips_loc": (0.0, 0.0, -0.09),
        H: (16, 0, 0), S0: (18, 0, 0), S1: (16, 0, 0), S2: (14, 0, 0), NK: (-16, 0, 0), HD: (-18, 0, 0),
        LU: (-12, 4, 0), LL: (28, 0, 0), LFT: (-12, 0, 0),
        RU: (-36,-4, 0), RL: (76, 0, 0), RFT: ( 12, 0, 0),
    }
    tr_sr = {
        "hips_loc": (0.0, 0.0, -0.02),
        H: (14, -4, 10), S0: (16, 0, -6), S1: (15, 0, -8), S2: (12, 0, -10), NK: (-16, 0, 6), HD: (-18, 0, 6),
        LU: ( 34, 4, 0), LL: (52, 0, 0), LFT: ( 24, 0, 0),
        RU: (-46,-4, 0), RL: (28, 0, 0), RFT: (-10, 0, 0),
    }
    tr_mr = {
        "hips_loc": (0.0, 0.0, -0.09),
        H: (16, 0, 0), S0: (18, 0, 0), S1: (16, 0, 0), S2: (14, 0, 0), NK: (-16, 0, 0), HD: (-18, 0, 0),
        LU: (-36, 4, 0), LL: (76, 0, 0), LFT: ( 12, 0, 0),
        RU: (-12,-4, 0), RL: (28, 0, 0), RFT: (-12, 0, 0),
    }
    club_run_keys = [
        (1,  with_heavy_club(tr_sl, -0.04, -0.06, -0.04, (-0.34, -0.60, 0.72))),
        (7,  with_heavy_club(tr_ml, -0.02, -0.08, -0.08, (-0.30, -0.66, 0.68))),
        (13, with_heavy_club(tr_sr,  0.02, -0.04, -0.04, (-0.36, -0.58, 0.73))),
        (19, with_heavy_club(tr_mr, -0.02, -0.08, -0.08, (-0.30, -0.66, 0.68))),
        (25, with_heavy_club(tr_sl, -0.04, -0.06, -0.04, (-0.34, -0.60, 0.72))),
    ]
    actions.append(ac.build_action(arm, "Club_Run", club_run_keys, end_frame=24))
    actions.append(ac.build_action(arm, "Run", club_run_keys, end_frame=24))

    # --------------------------------------------------------------------------
    # 4. Club_Smash (42f) & Attack alias: BRUTAL TWO-HANDED OVERHEAD CLUB SLAM!
    #    Beat 1 (f1..f16): Plant wide, heave giant club HIGH OVERHEAD, roar back!
    #    Beat 2 (f16..f21): Explosive 5-frame downward smash straight into ground!
    #    Beat 3 (f21..f28): Heavy ground-crunch impact hold & tremor!
    #    Beat 4 (f28..f42): Weighty wrench-up recovery back to Club_Idle!
    # --------------------------------------------------------------------------
    sm_lift = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, 0.04, -0.07),
        H: (4, 0, -4), S0: (0, 0, -2), S1: (-4, 0, -2), S2: (-6, 0, -2),
        NK: (-6, 0, 2), HD: (-10, 0, 2),
        "ik_r": (Vector((-0.10, -0.22, 1.54)), Vector((-0.82, 0.20, -0.54)), Vector((0.04, -0.20, 0.98)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.82, 0.20, -0.54))),
        LU: (-20, 8, 0), LL: (30, 0, 0), LFT: (-10, 0, 0),
        RU: ( 10,-8, 0), RL: (18, 0, 0), RFT: ( -6, 0, 0),
    })
    sm_apex = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, 0.08, -0.02),
        H: (-10, 0, -2), S0: (-16, 0, 0), S1: (-20, 0, 0), S2: (-22, 0, 0),
        NK: (-18, 0, 0), HD: (-24, 0, 0),
        # Both hands high above & slightly behind head, feet planted solidly on floor!
        "ik_r": (Vector((-0.06, 0.06, 1.94)), Vector((-0.78, -0.45, -0.40)), Vector((0.02, 0.56, 0.82)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.78, -0.45, -0.40))),
        LU: (-16, 8, 0), LL: (16, 0, 0), LFT: ( 0, 0, 0),
        RU: ( 12,-8, 0), RL: (14, 0, 0), RFT: ( 2, 0, 0),
    })
    sm_mid = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, -0.08, -0.08),
        H: (16, 0, 0), S0: (22, 0, 0), S1: (26, 0, 0), S2: (28, 0, 0),
        NK: (-8, 0, 0), HD: (-10, 0, 0),
        # Club whipping downward at blistering speed in front of head!
        "ik_r": (Vector((-0.05, -0.44, 1.54)), Vector((-0.82, 0.25, -0.50)), Vector((0.02, -0.96, 0.26)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.82, 0.25, -0.50))),
        LU: (-24, 8, 0), LL: (30, 0, 0), LFT: (-6, 0, 0),
        RU: ( 18,-8, 0), RL: (22, 0, 0), RFT: ( 4, 0, 0),
    })
    sm_impact = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, -0.20, -0.26),
        H: (34, 0, 2), S0: (40, 0, 2), S1: (44, 0, 2), S2: (46, 0, 2),
        NK: (-20, 0, 0), HD: (-24, 0, 0),
        # Full ground crunch! Club shaft angled downward so massive studded head slams Z ~ 0.08m!
        "ik_r": (Vector((-0.05, -0.48, 0.80)), Vector((-0.78, 0.45, 0.42)), Vector((0.02, -0.78, -0.62)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.78, 0.45, 0.42))),
        LU: (-50, 10, 0), LL: (66, 0, 0), LFT: (-16, 0, 0),
        RU: ( 18,-10, 0), RL: (44, 0, 0), RFT: (  6, 0, 0),
    })
    sm_quake = ac.compose_pose(sm_impact, {
        "hips_loc": (0.0, -0.19, -0.28),
        S1: (46, 0, 0), S2: (48, 0, 0),
        "ik_r": (Vector((-0.05, -0.49, 0.77)), Vector((-0.78, 0.45, 0.42)), Vector((0.02, -0.76, -0.65)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.78, 0.45, 0.42))),
    })
    sm_heft = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, -0.08, -0.14),
        H: (18, 0, -6), S0: (22, 0, 0), S1: (22, 0, 2), S2: (18, 0, 4),
        NK: (-12, 0, 0), HD: (-14, 0, 0),
        "ik_r": (Vector((-0.22, -0.34, 0.90)), Vector((-0.80, 0.45, -0.40)), Vector((-0.18, -0.82, 0.54)).normalized()),
        "ik_l_on_spear": (-0.22, Vector((0.78, 0.40, -0.45))),
        LU: (-32, 8, 0), LL: (44, 0, 0), LFT: (-12, 0, 0),
        RU: ( 12,-8, 0), RL: (28, 0, 0), RFT: ( -4, 0, 0),
    })

    smash_keys = [
        (1,  CLUB_IDLE_BASE),
        (8,  sm_lift),
        (16, sm_apex),
        (19, sm_mid),
        (22, sm_impact),
        (25, sm_quake),
        (28, sm_impact),
        (35, sm_heft),
        (42, CLUB_IDLE_BASE),
    ]
    for aname in ("Club_Smash", "Attack"):
        act_sm, fr_sm = ac.build_action(arm, aname, smash_keys, interpolation='BEZIER')
        # Linear snapping on the explosive downward slam frames (16..22) for MAXIMUM impact feel!
        for fc in ac.get_action_fcurves(act_sm):
            for kp in fc.keyframe_points:
                if 16 <= kp.co.x <= 22:
                    kp.interpolation = 'LINEAR'
            fc.update()
        actions.append((act_sm, fr_sm))

    # --------------------------------------------------------------------------
    # 5. Club_Swing (34f): Heavy two-handed horizontal bone-crushing cleave!
    # --------------------------------------------------------------------------
    sw_coil = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.04, 0.06, -0.09),
        H: (8, 0, -34), S0: (8, 0, -28), S1: (6, 0, -32), S2: (4, 0, -36),
        NK: (-4, 0, 28), HD: (-6, 0, 34),
        "ik_r": (Vector((-0.44, 0.10, 1.18)), Vector((-0.85, 0.35, -0.35)), Vector((-0.82, 0.42, 0.38)).normalized()),
        "ik_l_on_spear": (0.24, Vector((0.65, 0.55, -0.50))),
        LU: (-24, 6, 0), LL: (34, 0, 0), LFT: (-10, 0, 0),
        RU: ( 18,-6, 0), RL: (28, 0, 0), RFT: (  4, 0, 0),
    })
    sw_hit = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (-0.04, -0.14, -0.11),
        H: (12, 0, 16), S0: (16, 0, 18), S1: (16, 0, 22), S2: (14, 0, 26),
        NK: (-10, 0, -18), HD: (-12, 0, -24),
        "ik_r": (Vector((0.06, -0.46, 1.12)), Vector((-0.65, 0.35, -0.65)), Vector((0.36, -0.92, 0.10)).normalized()),
        "ik_l_on_spear": (0.24, Vector((0.82, 0.25, -0.50))),
        LU: (-34, 6, 0), LL: (40, 0, 0), LFT: (-8, 0, 0),
        RU: ( 22,-6, 0), RL: (26, 0, 0), RFT: (10, 0, 0),
    })
    sw_follow = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (-0.06, -0.12, -0.10),
        H: (10, 0, 34), S0: (14, 0, 34), S1: (14, 0, 38), S2: (12, 0, 42),
        NK: (-8, 0, -28), HD: (-10, 0, -34),
        "ik_r": (Vector((0.34, -0.20, 1.16)), Vector((-0.50, 0.65, -0.55)), Vector((0.86, -0.42, 0.28)).normalized()),
        "ik_l_on_spear": (0.24, Vector((0.85, 0.35, -0.35))),
        LU: (-30, 6, 0), LL: (36, 0, 0), LFT: (-8, 0, 0),
        RU: ( 20,-6, 0), RL: (26, 0, 0), RFT: ( 8, 0, 0),
    })
    act_sw, fr_sw = ac.build_action(arm, "Club_Swing", [
        (1, CLUB_IDLE_BASE), (10, sw_coil), (15, sw_hit), (20, sw_follow), (25, sw_follow), (34, CLUB_IDLE_BASE),
    ])
    for fc in ac.get_action_fcurves(act_sw):
        for kp in fc.keyframe_points:
            if 10 <= kp.co.x <= 15:
                kp.interpolation = 'LINEAR'
        fc.update()
    actions.append((act_sw, fr_sw))

    # 6. Hit_React (20f): Heavy armored flinch (stays gripping the heavy club!)
    th_snap = ac.compose_pose(CLUB_IDLE_BASE, {
        "hips_loc": (0.0, 0.10, -0.06),
        H: (-6, 0, -14), S0: (-10, 0, -12), S1: (-12, 0, -14), S2: (-10, 0, -14),
        NK: (-14, 0, 8), HD: (-18, 0, 12),
        "ik_r": (Vector((-0.36, -0.14, 1.04)), Vector((-0.82, 0.45, -0.35)), Vector((-0.34, -0.32, 0.88)).normalized()),
        "ik_l": (Vector(( 0.40, -0.06, 0.98)), Vector(( 0.85, 0.35, -0.40))),
    })
    actions.append(ac.build_action(arm, "Hit_React", [
        (1, CLUB_IDLE_BASE), (6, th_snap), (12, CLUB_IDLE_BASE), (20, CLUB_IDLE_BASE),
    ]))

    # 7. Death (44f): Heavy armored collapse calibrated flush at Z = 0.0
    d_stag = ac.compose_pose(IB, {
        "hips_loc": (0.0, 0.12, -0.06),
        H: (-12, 0, -8), S0: (-16, 0, -8), S1: (-18, 0, -10), S2: (-16, 0, -10),
        NK: (-18, 0, 8), HD: (-22, 0, 14),
        LA: (-50, -12, -16), LF: (-76, -4, -10),
        RA: (-46,  14,  18), RF: (-70,  6,  14),
        LU: (-18, 5, 0), LL: (28, 0, 0), LFT: (-8, 0, 0),
        RU: ( 12,-5, 0), RL: (26, 0, 0), RFT: ( 6, 0, 0),
    })
    d_knees = ac.compose_pose(IB, {
        "hips_loc": (0.0, 0.16, -0.34),
        H: (-18, 0, 0), S0: (-12, 0, -4), S1: (-10, 0, -6), S2: (-8, 0, -6),
        NK: (-16, 0, 8), HD: (-20, 0, 12),
        LA: (-22, 22, 0), LF: (-35, 22, 0),
        RA: (-16, -24, 0), RF: (-28, -22, 0),
        LU: (-52, 6, 0), LL: (96, 0, 0), LFT: (22, 0, 0),
        RU: (-48, -6, 0), RL: (92, 0, 0), RFT: (20, 0, 0),
    })
    d_rest = ac.compose_pose(IB, {
        "hips_loc": (0.0, 0.30, -0.71),
        H: (-88, 0, 4), S0: (-89, 0, 6), S1: (-90, 0, 8), S2: (-90, 0, 10),
        NK: (-88, 0, 12), HD: (-86, 0, 20),
        LA: (-10, -28, -28), LF: (-6, -24, -18),
        RA: (-8,   30,  24), RF: (-4,  26,  16),
        LU: (-88,  10, 0), LL: (-86, 0, 0), LFT: (-38, 0, 0),
        RU: (-88, -12, 0), RL: (-82, 0, 0), RFT: (-32, 0, 0),
    })
    actions.append(ac.build_action(arm, "Death", [
        (1, CLUB_IDLE_BASE), (8, d_stag), (18, d_knees), (32, d_rest), (44, d_rest),
    ]))

    return actions


# ==============================================================================
# EXPORT & STUDIO RENDERING PIPELINE
# ==============================================================================

def push_actions_to_nla(arm, built_actions):
    arm.animation_data.action = None
    for act, (f0, f1) in built_actions:
        track = arm.animation_data.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, int(f0), act)
        strip.action_frame_start = f0
        strip.action_frame_end = f1
        strip.name = act.name
        track.mute = False


def export_rigged_glb(objs, filepath):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=filepath,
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
    print(f"Exported animated GLB -> {filepath} ({os.path.getsize(filepath)} bytes)")


def export_static_glb(obj, filepath):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        use_selection=True,
        export_format='GLB',
        export_yup=True,
    )
    print(f"Exported static GLB -> {filepath} ({os.path.getsize(filepath)} bytes)")


def build_and_export_warrior():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30

    bpy.ops.import_scene.fbx(filepath=INPUT_FBX)
    arm = bpy.data.objects["Armature"]
    arm.name = "Armature_Enemy_Warrior"
    mesh_obj = bpy.data.objects["Player_Caveman"]
    mesh_obj.name = "Enemy_Warrior_Body"
    ac.restore_ps1_materials(mesh_obj)

    emats = make_enemy_materials()
    retint_base_caveman_mesh(mesh_obj, emats["skin_warrior"], emats["pelt_dark"], emats["leather_arm"])
    gear_obj = build_warrior_outfit(arm, mesh_obj, emats, scene.collection)

    built = ac.make_all_animations(arm)
    # Remove swimming actions from enemy warrior & add clean "Attack" alias of Spear_Thrust
    keep_names = {"Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Hit_React", "Death"}
    built = [(act, fr) for act, fr in built if act.name in keep_names]
    act_map = {act.name: (act, fr) for act, fr in built}
    ac.auto_ground_death_pose(arm, mesh_obj, act_map["Death"][0])

    # Add "Attack" alias of Spear_Thrust so Godot generic attack triggers work automatically!
    atk_act = act_map["Spear_Thrust"][0].copy()
    atk_act.name = "Attack"
    built.append((atk_act, act_map["Spear_Thrust"][1]))

    push_actions_to_nla(arm, built)
    print(f"=== ENEMY WARRIOR: {len(built)} ACTIONS (verts body={len(mesh_obj.data.vertices)}, gear={len(gear_obj.data.vertices)}) ===")
    export_rigged_glb([arm, mesh_obj, gear_obj], WARRIOR_GLB_OUT)
    shutil.copy2(WARRIOR_GLB_OUT, WARRIOR_GODOT_OUT)


def build_and_export_tanker_and_renders():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30

    # 1. Build & export Heavy Wooden Club first!
    club_obj = build_heavy_wooden_club(scene.collection)
    print(f"Heavy Wooden Club: verts={len(club_obj.data.vertices)}, polys={len(club_obj.data.polygons)}")
    export_static_glb(club_obj, CLUB_GLB_OUT)
    shutil.copy2(CLUB_GLB_OUT, CLUB_GODOT_OUT)
    bpy.data.objects.remove(club_obj, do_unlink=True)

    # 2. Build & animate Tanker (Udam Heavy Crusher)
    bpy.ops.import_scene.fbx(filepath=INPUT_FBX)
    arm = bpy.data.objects["Armature"]
    arm.name = "Armature_Enemy_Tanker"
    mesh_obj = bpy.data.objects["Player_Caveman"]
    mesh_obj.name = "Enemy_Tanker_Body"
    ac.restore_ps1_materials(mesh_obj)

    emats = make_enemy_materials()
    retint_base_caveman_mesh(mesh_obj, emats["skin_tanker"], emats["pelt_dark"], emats["leather_arm"])
    tuck_crown_hair_for_helmet(mesh_obj)
    bulk_up_tanker_body(mesh_obj)
    armor_obj = build_tanker_armor(arm, mesh_obj, emats, scene.collection)

    built = make_tanker_animations(arm)
    act_map = {act.name: act for act, _ in built}
    ac.auto_ground_death_pose(arm, mesh_obj, act_map["Death"])

    push_actions_to_nla(arm, built)
    print(f"=== ENEMY TANKER: {len(built)} ACTIONS (verts body={len(mesh_obj.data.vertices)}, armor={len(armor_obj.data.vertices)}) ===")
    for act, (f0, f1) in built:
        print(f"  {act.name:14s}: frames {f0}..{f1} ({(f1 - f0) / 30.0:.2f}s)")

    export_rigged_glb([arm, mesh_obj, armor_obj], TANKER_GLB_OUT)
    shutil.copy2(TANKER_GLB_OUT, TANKER_GODOT_OUT)

    # Verify exact mathematical two-handed club grip alignment (NLA muted)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    ac.measure_hand_spear_alignment(arm, act_map["Club_Idle"],  [1, 16, 46])
    ac.measure_hand_spear_alignment(arm, act_map["Club_Smash"], [1, 8, 16, 19, 22, 25, 35])
    ac.measure_hand_spear_alignment(arm, act_map["Club_Swing"], [1, 10, 15, 20])

    # Mount Heavy Wooden Club directly onto RightHand bone with EXACT Godot alignment!
    club_prev = ac.attach_weapon_exact(arm, CLUB_GLB_OUT, "Prev_Heavy_Club", RH)

    # Studio Floor, Lights & Camera
    bm_g = bmesh.new()
    bmesh.ops.create_grid(bm_g, x_segments=1, y_segments=1, size=14.0)
    mg = bpy.data.meshes.new("Prev_Floor"); bm_g.to_mesh(mg); bm_g.free()
    floor = bpy.data.objects.new("Prev_Floor", mg)
    scene.collection.objects.link(floor)
    mf = bpy.data.materials.new("Prev_Floor_Mat"); mf.use_nodes = True
    mf.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.19, 0.16, 0.13, 1.0)
    mf.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.96
    floor.data.materials.append(mf)

    world = bpy.data.worlds.new("EnemyStudioWorld"); scene.world = world; world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.30, 0.36, 0.40, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.90

    sun_d = bpy.data.lights.new("Sun", type='SUN'); sun_d.energy = 3.3
    sun = bpy.data.objects.new("Sun", sun_d); scene.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(48), math.radians(16), math.radians(-36)), 'XYZ')

    fill_d = bpy.data.lights.new("Fill", type='AREA'); fill_d.energy = 140.0; fill_d.size = 3.0; fill_d.color = (0.78, 0.88, 1.0)
    fill = bpy.data.objects.new("Fill", fill_d); scene.collection.objects.link(fill)
    fill.location = Vector((3.2, -3.0, 2.2))
    fill.rotation_euler = (Vector((0, 0, 1.1)) - fill.location).to_track_quat('-Z', 'Y').to_euler()

    cam_d = bpy.data.cameras.new("PrevCam"); cam_d.lens = 38.0
    cam = bpy.data.objects.new("PrevCam", cam_d); scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.filter_size = 0.01
    scene.render.resolution_x = 420
    scene.render.resolution_y = 340

    # Render 2x3 Tanker Club Smash & Swing Contact Sheet!
    smash_shots = [
        ("Club_Idle",   1, (-1.0, -3.6, 1.45), (0.0, -0.15, 1.12)),   # Front-3/4 Ready Guard
        ("Club_Smash", 16, (-3.1, -2.0, 1.60), (0.0, -0.10, 1.28)),   # Beat 1: High Overhead Wind-up!
        ("Club_Smash", 19, (-3.1, -2.0, 1.45), (0.0, -0.35, 1.12)),   # Beat 2: Mid-Slam Downswing!
        ("Club_Smash", 22, (-3.1, -2.0, 1.25), (0.0, -0.55, 0.78)),   # Beat 3: Full Ground Impact Crunch!
        ("Club_Smash", 22, (-0.7, -3.7, 1.35), (0.0, -0.55, 0.78)),   # Beat 3 (Front view): Ground Smash!
        ("Club_Swing", 15, (-0.9, -3.7, 1.45), (0.0, -0.30, 1.05)),   # Bonus: Heavy Horizontal Cleave!
    ]
    tmps = []
    for idx, (aname, frame, cloc, ctgt) in enumerate(smash_shots):
        arm.animation_data.action = act_map[aname]
        scene.frame_set(frame)
        cam.location = Vector(cloc)
        cam.rotation_euler = (Vector(ctgt) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        p = os.path.join(RENDER_DIR, f"_tmp_tk_{idx}_{aname}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tmps.append(p)
    ac.stitch_contact_sheet(tmps, SMASH_SHEET_OUT, cols=3, cell_w=420, cell_h=340)
    for p in tmps:
        try:
            os.remove(p)
        except OSError:
            pass

    # Side-by-side Showcase: Regular Enemy (left) + Tanker (center, 1.15x) + Heavy Club (right)
    arm.animation_data.action = act_map["Club_Idle"]
    scene.frame_set(1)
    arm.location = Vector((0.35, 0.0, 0.0))
    arm.scale = Vector((1.15, 1.15, 1.15))

    # Import Warrior GLB into showcase
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=WARRIOR_GLB_OUT)
    w_added = [o for o in bpy.data.objects if o not in before]
    w_roots = [o for o in w_added if o.parent is None]
    w_arm = next((o for o in w_added if o.type == 'ARMATURE'), None)
    for r in w_roots:
        r.location = Vector((-1.25, 0.0, 0.0))
    if w_arm is not None:
        if w_arm.animation_data:
            for tr in w_arm.animation_data.nla_tracks:
                tr.mute = True
            sp_act = next((a for a in bpy.data.actions if "Spear_Idle" in a.name), None)
            if sp_act:
                w_arm.animation_data.action = sp_act
        ac.attach_weapon_exact(w_arm, SPEAR_GLB, "Prev_Warrior_Spear", RH)

    # Import standalone Heavy Club on right for crisp closeup comparison
    before_c = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=CLUB_GLB_OUT)
    c_added = [o for o in bpy.data.objects if o not in before_c and o.type == 'MESH']
    if c_added:
        c_added[0].location = Vector((1.65, -0.15, 0.42))
        c_added[0].rotation_euler = Euler((0.0, math.radians(-16.0), math.radians(18.0)), 'XYZ')

    scene.frame_set(1)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    cam.data.lens = 38.0
    cam.location = Vector((0.22, -6.10, 1.56))
    cam.rotation_euler = (Vector((0.22, 0.0, 1.24)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = SHOWCASE_OUT
    bpy.ops.render.render(write_still=True)

    # Save .blend cleanly
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print("DONE! Saved showcase & smash sheet:", SHOWCASE_OUT, SMASH_SHEET_OUT)


def main():
    build_and_export_warrior()
    build_and_export_tanker_and_renders()


if __name__ == "__main__":
    main()
