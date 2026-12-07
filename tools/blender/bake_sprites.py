"""F-5: Blender sprite bake for Wiggle Loop 2 (Flutter).

Models every board piece procedurally in Blender (no asset files), renders each
one with Cycles to a transparent 256x256 tile-sized sprite, and packs them into
app/assets/sprites/atlas.png + atlas.json.

Conventions
- One tile = 1 Blender unit, centred on the origin; the camera frames exactly one
  tile, so every sprite is drawn at tile size in the game.
- Screen up (north) = Blender +Y. Track pieces use the game's rotation-0 layout
  (corner N-E, straight N-S, tee N-E-S, stub centre->E, exit stub W->centre).
- Pieces that ROTATE in the game (tracks) are lit straight down so their
  shading stays correct at any rotation. Static, standing objects (stars, rocks,
  critters, signposts, flags) use a slight 3/4 camera for depth.
- The snake ball is rendered white: the game tints it with the skin colour.

Run (Python 3.13 + `pip install bpy==5.3.0 pillow`):
    python tools/blender/bake_sprites.py            # all sprites
    python tools/blender/bake_sprites.py star rock  # just some (debugging)
"""
import json
import math
import os
import sys

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT_DIR = os.path.join(ROOT, 'app', 'assets', 'sprites')
# E-6: WIGGLE_RES=360 bakes the HD set (atlas_hd.*) for QHD+ screens, tablets
# and focus-mode zoom; 360 is the largest tile whose 101-sprite grid still fits
# one 4096 px texture (the GPU limit on most phones). The 256 set stays default.
RES = int(os.environ.get('WIGGLE_RES', '256'))
HD = RES != 256
TMP = os.path.join(ROOT, 'tools', 'out', 'sprites' + (f'_{RES}' if HD else ''))
# R-1: WIGGLE_RES=512 bakes the Ultra set (atlas_uhd_<group>.*) for strong
# phones with sharp screens. 105 sprites at 512 px can't share one 4096 px
# texture, so the Ultra set is split into pages by what a board look needs
# (shared, one object set, one tube kind); the app loads only its look's pages.
UHD = RES >= 448
ATLAS = 'atlas_uhd' if UHD else ('atlas_hd' if HD else 'atlas')


WORLD_PREFIXES = ('day_', 'night_', 'mono_', 'desert_', 'rain_')


def uhd_group(n):
    # U-1: one Ultra page per world (its slabs, tubes and objects) + the menu art
    for p in WORLD_PREFIXES:
        if n.startswith(p):
            return p[:-1]
    return 'base'


def hexcol(h, a=1.0):
    h = h.lstrip('#')
    srgb = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (*lin, a)


# ---- scene setup -------------------------------------------------------------
def reset(tilt_deg=0.0, sun_tilt_deg=0.0, sun_strength=2.2, ambient=0.42, world_col='#f4f1ff'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.cycles.samples = 64
    s.cycles.use_denoising = True
    s.render.resolution_x = s.render.resolution_y = RES
    s.render.film_transparent = True
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    s.view_settings.view_transform = 'Standard'
    s.view_settings.look = 'None'
    world = bpy.data.worlds.new('w')
    world.use_nodes = True
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = hexcol(world_col)
    bg.inputs['Strength'].default_value = ambient
    s.world = world
    cam_data = bpy.data.cameras.new('cam')
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = 1.0
    cam = bpy.data.objects.new('cam', cam_data)
    s.collection.objects.link(cam)
    t = math.radians(tilt_deg)
    cam.location = (0, -10 * math.sin(t), 10 * math.cos(t))
    cam.rotation_euler = (t, 0, 0)
    s.camera = cam
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
    sun.data.energy = sun_strength
    sun.data.angle = math.radians(18)  # soft shadows
    st = math.radians(sun_tilt_deg)
    sun.rotation_euler = (st, -st * 0.6, 0)  # from top-left-front when tilted
    s.collection.objects.link(sun)
    return s


def mat(name, color, rough=0.45, coat=0.0, emission=None, emit_strength=0.0, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = hexcol(color)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metallic
    if coat and 'Coat Weight' in p.inputs:
        p.inputs['Coat Weight'].default_value = coat
        p.inputs['Coat Roughness'].default_value = 0.08
    if emission and 'Emission Color' in p.inputs:
        p.inputs['Emission Color'].default_value = hexcol(emission)
        p.inputs['Emission Strength'].default_value = emit_strength
    return m


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def shadow_catcher(z=0.0):
    bpy.ops.mesh.primitive_plane_add(size=3, location=(0, 0, z))
    pl = bpy.context.active_object
    pl.is_shadow_catcher = True
    return pl


def smooth(obj, bevel=0.0, segments=4, subsurf=0):
    if bevel:
        b = obj.modifiers.new('bevel', 'BEVEL')
        b.width = bevel
        b.segments = segments
        b.limit_method = 'NONE'
    if subsurf:
        sd = obj.modifiers.new('sub', 'SUBSURF')
        sd.levels = subsurf
        sd.render_levels = subsurf
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def box(sx, sy, sz, z, material, bevel=0.08):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, z))
    o = bpy.context.active_object
    o.scale = (sx, sy, sz)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    smooth(o, bevel=bevel, segments=6)
    o.data.materials.append(material)
    return o


def tube(points, radius, material, z, caps=True):
    cu = bpy.data.curves.new('tube', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = radius
    cu.bevel_resolution = 6
    cu.use_fill_caps = caps
    sp = cu.splines.new('POLY')
    sp.points.add(len(points) - 1)
    for i, (x, y) in enumerate(points):
        sp.points[i].co = (x, y, z, 1)
    o = link(bpy.data.objects.new('tube', cu))
    o.data.materials.append(material)
    return o


def arc(cx, cy, r, a0, a1, n=24):
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def render(name):
    os.makedirs(TMP, exist_ok=True)
    s = bpy.context.scene
    s.render.filepath = os.path.join(TMP, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('baked', name)


# ---- sprites -------------------------------------------------------------------
TRACK_R = 0.125  # tube radius (track width 0.25 tile)
H = 0.5          # half tile; tubes run past the frame so edges cut flush

TRACK_SHAPES = {
    'straight': [[(0, -0.6), (0, 0.6)]],
    'corner': [arc(0.5, 0.5, 0.5, math.pi, 1.5 * math.pi)],
    'tee': [[(0, -0.6), (0, 0.6)], [(0, 0), (0.6, 0)]],
    'cross': [[(0, -0.6), (0, 0.6)], [(-0.6, 0), (0.6, 0)]],
    'stub': [[(0.08, 0), (0.6, 0)]],       # den / portal mouth: centre -> E
    'exitstub': [[(-0.6, 0), (-0.06, 0)]],  # exit: W -> centre
}


def star_mesh(r_out, r_in, depth, material, z):
    verts, faces = [], []
    n = 10
    for i in range(n):
        a = math.pi / 2 + i * math.pi / 5
        r = r_out if i % 2 == 0 else r_in
        verts.append((r * math.cos(a), r * math.sin(a), z + depth / 2))
        verts.append((r * math.cos(a), r * math.sin(a), z - depth / 2))
    verts.append((0, 0, z + depth * 0.95))  # puffy centre (top)
    verts.append((0, 0, z - depth / 2))
    top, bot = len(verts) - 2, len(verts) - 1
    for i in range(n):
        j = (i + 1) % n
        faces.append((2 * i, 2 * j, top))
        faces.append((2 * j + 1, 2 * i + 1, bot))
        faces.append((2 * i, 2 * i + 1, 2 * j + 1, 2 * j))
    me = bpy.data.meshes.new('star')
    me.from_pydata(verts, [], faces)
    o = link(bpy.data.objects.new('star', me))
    smooth(o, bevel=0.025, segments=3)
    o.data.materials.append(material)
    return o


def bake_calendar():
    """Tear-off desk calendar lying on the board: cream page block, candy-pink
    binding with two rings. The page stays blank: the game prints the date."""
    reset(tilt_deg=24, sun_tilt_deg=28, sun_strength=2.2, ambient=0.42)
    shadow_catcher(0)
    pages = mat('pages', '#fffaf0', rough=0.6, coat=0.2)
    edge = mat('edge', '#f1e4cf', rough=0.7)
    pink = mat('binding', '#ff6b8b', rough=0.35, coat=0.8)
    box(0.7, 0.62, 0.05, 0.025, edge, bevel=0.03).location = (0, -0.06, 0.025)     # page stack
    box(0.68, 0.6, 0.04, 0.06, pages, bevel=0.03).location = (0, -0.05, 0.065)    # top page
    box(0.74, 0.2, 0.1, 0.09, pink, bevel=0.05).location = (0, 0.27, 0.09)        # binding
    ring = mat('ring', '#c9cdd8', rough=0.2, metallic=0.9)
    for sx in (-0.18, 0.18):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.06, minor_radius=0.018, location=(sx, 0.19, 0.15))
        r = smooth(bpy.context.active_object)
        r.rotation_euler = (0, math.radians(90), 0)
        r.data.materials.append(ring)
    render('calendar')


def teardrop(r, z, material, sharp=0.95, stretch=1.9, y=0.0, lean=0.0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(0, 0, 0), segments=40, ring_count=24)
    o = bpy.context.active_object
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (v.co.z + r) / (2 * r)))  # 0 bottom .. 1 top
        k = 1 - sharp * t ** 1.4
        v.co.x *= k
        v.co.y *= k
        if v.co.z > 0:
            v.co.z *= stretch
        v.co.x += lean * r * math.sin(t * math.pi * 1.2) * t  # flicker lean near the tip
    o.location = (0, y, z)
    smooth(o)
    o.data.materials.append(material)
    return o


def bake_flame():
    """Streak flame: three nested candy teardrops, warm emission so it glows."""
    reset(tilt_deg=60, sun_tilt_deg=30, sun_strength=2.0, ambient=0.5)
    teardrop(0.2, 0.14, mat('flame_out', '#ff7a3d', rough=0.3, coat=1.0, emission='#ff5a1f', emit_strength=0.5), lean=0.5)
    teardrop(0.13, 0.11, mat('flame_mid', '#ffc93c', rough=0.3, coat=1.0, emission='#ffb300', emit_strength=0.6), y=-0.1, lean=-0.4)
    teardrop(0.065, 0.08, mat('flame_core', '#fff4c2', rough=0.3, emission='#fff0a0', emit_strength=0.8), y=-0.17)
    render('flame')


# ===== F-11: SPEED MEDAL ART =====
MEDALS = {
    'gold': ('#ffc93c', '#ffb300', '#3fa9f5'),
    'silver': ('#dfe4ee', '#b9c2d3', '#ff6b8b'),
    'bronze': ('#e0995a', '#b8692f', '#3fd69b'),
}


def bake_medal(kind):
    """A candy-metal coin with an embossed star, hanging from a two-tail ribbon."""
    face, rim, ribbon = MEDALS[kind]
    reset(tilt_deg=22, sun_tilt_deg=30, sun_strength=2.3, ambient=0.42)
    shadow_catcher(0)
    metal = mat('m_' + kind, face, rough=0.22, coat=1.0, metallic=0.55)
    edge = mat('e_' + kind, rim, rough=0.3, coat=0.8, metallic=0.6)
    rib = mat('r_' + kind, ribbon, rough=0.5, coat=0.3)
    for sx, ang in ((-0.09, 20), (0.09, -20)):  # ribbon tails behind the coin
        r = box(0.13, 0.42, 0.03, 0.02, rib, bevel=0.012)
        r.location = (sx, 0.2, 0.02)
        r.rotation_euler = (0, 0, math.radians(ang))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.27, depth=0.08, location=(0, -0.05, 0.06), vertices=64)
    smooth(bpy.context.active_object, bevel=0.025).data.materials.append(edge)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.215, depth=0.05, location=(0, -0.05, 0.09), vertices=64)
    smooth(bpy.context.active_object, bevel=0.015).data.materials.append(metal)
    st = star_mesh(0.15, 0.07, 0.05, edge, 0.125)
    st.location = (0, -0.05, 0)
    render('medal_' + kind)


# ===== F-12: POWER-UP ART =====
def spiral_shell(m_a, m_b, chunky=False):
    """Beads along a growing logarithmic spiral, alternating two materials:
    reads as a coiled shell at sprite size (the spiral = going back)."""
    n = 26
    for i in range(n):
        t = i * 0.48
        grow = math.exp(0.15 * t)
        rad = 0.022 * grow * (1.15 if chunky else 1.0)
        rr = 0.03 * grow
        x, y = rr * math.cos(t), rr * math.sin(t)
        z = 0.06 + rad * 0.9 + 0.006 * (n - i)  # the coil rises to its tip
        sphere(min(rad, 0.12), (x - 0.03, y + 0.03, z), m_a if (i // 2) % 2 else m_b, scale=(1, 1, 0.8), seg=32)


def bake_beetle():
    """The rival Beetle seen from above, facing north (+Y). The shell is white:
    the game tints it per chapter; legs, head and seam stay dark."""
    reset(sun_tilt_deg=24, sun_strength=2.2, ambient=0.45)
    shadow_catcher(0)
    dark = mat('beetle_dark', '#2b3247', rough=0.4, coat=0.6)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(0, -0.03, 0.12), segments=48, ring_count=24)
    shell = smooth(bpy.context.active_object)
    shell.scale = (0.85, 1.1, 0.55)
    shell.data.materials.append(mat('beetle_shell', '#ffffff', rough=0.2, coat=1.0))
    seam = box(0.018, 0.5, 0.02, 0.2, dark, bevel=0.005)
    seam.location = (0, -0.05, 0.255)
    for x, y in ((-0.08, -0.12), (0.08, -0.12), (-0.09, 0.04), (0.09, 0.04)):  # shell spots
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.035, location=(x, y, 0.245))
        sp = smooth(bpy.context.active_object)
        sp.scale = (1, 1, 0.35)
        sp.data.materials.append(dark)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, location=(0, 0.27, 0.09))
    smooth(bpy.context.active_object).data.materials.append(dark)
    eye = mat('beetle_eye', '#ffffff', rough=0.3, emission='#ffffff', emit_strength=0.4)
    for sx in (-0.05, 0.05):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.028, location=(sx, 0.34, 0.15))
        smooth(bpy.context.active_object).data.materials.append(eye)
    for sx in (-1, 1):
        tube([(sx * 0.04, 0.35), (sx * 0.1, 0.43), (sx * 0.16, 0.45)], 0.012, dark, 0.14)  # antennae
        for y in (-0.15, -0.02, 0.11):  # six little legs
            tube([(sx * 0.17, y), (sx * 0.29, y - 0.04), (sx * 0.33, y - 0.09)], 0.016, dark, 0.05)
    render('beetle')


def bake_trophy():
    reset(tilt_deg=62, sun_tilt_deg=30, sun_strength=2.3, ambient=0.45)
    cam = bpy.context.scene.camera
    cam.data.ortho_scale = 1.1
    cam.location.z += 0.3
    cam.location.y += 0.25
    shadow_catcher(0)
    gold = mat('trophy_gold', '#ffc93c', rough=0.18, coat=1.0, metallic=0.6)
    inner = mat('trophy_inner', '#c98a12', rough=0.35, metallic=0.5)
    base = mat('trophy_base', '#8a5cf0', rough=0.4, coat=0.6)
    box(0.26, 0.2, 0.08, 0.04, base, bevel=0.025)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.035, depth=0.16, location=(0, 0, 0.16), vertices=32)
    smooth(bpy.context.active_object).data.materials.append(gold)
    bpy.ops.mesh.primitive_cone_add(radius1=0.06, radius2=0.19, depth=0.26, location=(0, 0, 0.37), vertices=48)
    smooth(bpy.context.active_object, bevel=0.01).data.materials.append(gold)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.19, minor_radius=0.02, location=(0, 0, 0.5))
    smooth(bpy.context.active_object).data.materials.append(gold)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.175, depth=0.01, location=(0, 0, 0.485), vertices=48)
    bpy.context.active_object.data.materials.append(inner)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.07, minor_radius=0.02, location=(sx * 0.19, 0, 0.38))
        h = smooth(bpy.context.active_object)
        h.rotation_euler = (math.radians(90), 0, 0)
        h.data.materials.append(gold)
    st = star_mesh(0.07, 0.032, 0.03, mat('trophy_star', '#fff4c2', rough=0.2, emission='#fff0a0', emit_strength=0.5), 0)
    st.rotation_euler = (math.radians(90 - 8), 0, 0)
    st.location = (0, -0.14, 0.36)
    render('trophy')


# ===== F-14: EVENT EMBLEMS =====
def bake_event_pumpkin():
    reset(tilt_deg=28, sun_tilt_deg=30, sun_strength=2.3, ambient=0.42)
    shadow_catcher(0)
    skin = mat('pumpkin', '#ff8a3d', rough=0.3, coat=0.9)
    for i in range(8):  # ribbed lobes around the middle
        a = i * math.pi / 4
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.17, location=(0.11 * math.cos(a), 0.11 * math.sin(a), 0.2), segments=32, ring_count=16)
        lobe = smooth(bpy.context.active_object)
        lobe.scale = (1.0, 1.0, 1.05)
        lobe.data.materials.append(skin)
    stem = box(0.06, 0.06, 0.13, 0.4, mat('pstem', '#5c8a3a', rough=0.6), bevel=0.02)
    stem.rotation_euler = (math.radians(-10), math.radians(8), 0)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.09, location=(0.1, 0.05, 0.42))
    leaf = smooth(bpy.context.active_object)
    leaf.scale = (1.2, 0.55, 0.15)
    leaf.data.materials.append(mat('pleaf', '#7cc35a', rough=0.5))
    render('event_pumpkin')


def bake_event_snow():
    reset(sun_tilt_deg=24, sun_strength=2.2, ambient=0.5)
    shadow_catcher(0)
    ice = mat('ice', '#bfeeff', rough=0.12, coat=1.0, emission='#9fe3ff', emit_strength=0.25)
    for i in range(6):
        a = i * math.pi / 3
        ca, sa = math.cos(a), math.sin(a)
        tube([(0, 0), (0.36 * ca, 0.36 * sa)], 0.035, ice, 0.08)
        for f in (0.18, 0.27):  # little side branches
            bx, by = f * ca, f * sa
            for side in (-1, 1):
                b2 = a + side * math.radians(45)
                tube([(bx, by), (bx + 0.09 * math.cos(b2), by + 0.09 * math.sin(b2))], 0.022, ice, 0.08)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.07, location=(0, 0, 0.09))
    smooth(bpy.context.active_object).data.materials.append(ice)
    render('event_snow')


def bake_event_blossom():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.2, ambient=0.45)
    shadow_catcher(0)
    petal = mat('petal', '#ffb3d1', rough=0.35, coat=0.6)
    for i in range(5):
        a = math.pi / 2 + i * 2 * math.pi / 5
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.15, location=(0.17 * math.cos(a), 0.17 * math.sin(a), 0.07), segments=32, ring_count=16)
        p = smooth(bpy.context.active_object)
        p.scale = (1.0, 0.85, 0.3)
        p.rotation_euler = (0, 0, a)
        p.data.materials.append(petal)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.09, location=(0, 0, 0.11))
    c = smooth(bpy.context.active_object)
    c.scale = (1, 1, 0.6)
    c.data.materials.append(mat('pistil', '#ffc93c', rough=0.4, emission='#ffb300', emit_strength=0.2))
    render('event_blossom')


def bake_event_sunny():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.2, ambient=0.5)
    shadow_catcher(0)
    sun = mat('sunface', '#ffd23f', rough=0.25, coat=1.0, emission='#ffb300', emit_strength=0.35)
    ray = mat('sunray', '#ff9f3d', rough=0.3, coat=0.8, emission='#ff7a1f', emit_strength=0.25)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.21, location=(0, 0, 0.14), segments=48, ring_count=24)
    o = smooth(bpy.context.active_object)
    o.scale = (1, 1, 0.65)
    o.data.materials.append(sun)
    for i in range(10):
        a = i * math.pi / 5
        bpy.ops.mesh.primitive_cone_add(radius1=0.06, radius2=0.0, depth=0.13, location=(0.31 * math.cos(a), 0.31 * math.sin(a), 0.1), vertices=24)
        r = smooth(bpy.context.active_object)
        r.rotation_euler = (0, math.radians(90), a)
        r.data.materials.append(ray)
    render('event_sunny')


# ===== G-3b: THEMED BOARD OBJECTS =====
# Every board look has its OWN objects, made of the look's material — not a
# recolour: Glass = crystal and frosted glass with a mint glow, Clay = chunky
# matte toy clay (soft pastels, cute eyes), Stone = carved speckled stone with
# bronze and moss. Each set covers the den, flag, star, key, lock, portal, rest
# pad, the three power-ups, the obstacles and the snake's bead (baked white,
# tinted by the skin). Sprite names are '<set>_<candy name>'; the game falls
# back to the candy sprite for anything a set lacks. Same cameras as the candy
# pieces, so every object sits on its tile the same way.
def sphere(r, loc, material, scale=(1, 1, 1), seg=48):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o = smooth(bpy.context.active_object)
    o.scale = scale
    o.data.materials.append(material)
    return o


def torus(R, r, loc, material, scale=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, major_segments=64, minor_segments=24)
    o = smooth(bpy.context.active_object)
    o.scale = scale
    o.rotation_euler = rot
    o.data.materials.append(material)
    return o


def cyl(r, depth, loc, material, bevel=0.0, verts=48, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, vertices=verts)
    o = smooth(bpy.context.active_object, bevel=bevel, segments=5)
    o.scale = scale
    o.data.materials.append(material)
    return o


def pennant(material, top=0.62, bottom=0.34, tip=0.4, thick=0.02, x0=0.02):
    me = bpy.data.meshes.new('cloth')
    me.from_pydata([(x0, 0, top), (tip, 0.02, (top + bottom) / 2), (x0, 0, bottom)], [], [(0, 1, 2)])
    cl = link(bpy.data.objects.new('cloth', me))
    cl.modifiers.new('solid', 'SOLIDIFY').thickness = thick
    cl.data.materials.append(material)
    return cl


def eyes(x, y, z, gap, r=0.045):
    white, black = mat('eyew', '#ffffff', rough=0.3, coat=0.6), mat('eyeb', '#1d2333', rough=0.2, coat=1)
    for sx in (-1, 1):
        sphere(r, (x + sx * gap, y, z), white, scale=(1, 0.7, 1.15))
        sphere(r * 0.55, (x + sx * gap, y - r * 0.55, z + r * 0.1), black)


def key_shape(m, bow=0.11, bow_r=0.035, chunk=1.0):
    torus(bow, bow_r * chunk, (-0.14, 0, 0.05), m)
    box(0.3, 0.06 * chunk, 0.05 * chunk, 0.05, m, bevel=0.015 * chunk).location = (0.09, 0, 0.05)
    box(0.05 * chunk, 0.1, 0.05 * chunk, 0.05, m, bevel=0.012 * chunk).location = (0.2, -0.06, 0.05)


def hourglass_frame(cap, bulb, sand, post, cap_r=0.2, chunky=False):
    bpy.context.scene.camera.data.ortho_scale = 1.35
    bpy.context.scene.camera.location.z += 0.25
    bpy.context.scene.camera.location.y += 0.2
    for z in (0.03, 0.57):
        cyl(cap_r, 0.07 if chunky else 0.05, (0, 0, z), cap, bevel=0.025 if chunky else 0.012)
    for z, flip in ((0.17, False), (0.43, True)):
        bpy.ops.mesh.primitive_cone_add(radius1=0.15, radius2=0.03, depth=0.26, location=(0, 0, z), vertices=48)
        c = smooth(bpy.context.active_object)
        if flip:
            c.rotation_euler = (math.radians(180), 0, 0)
        c.data.materials.append(bulb)
    bpy.ops.mesh.primitive_cone_add(radius1=0.12, radius2=0.0, depth=0.12, location=(0, 0, 0.11), vertices=32)
    smooth(bpy.context.active_object).data.materials.append(sand)
    if post is not None:
        for a in (0, 120, 240):
            x, y = 0.17 * math.cos(math.radians(a)), 0.17 * math.sin(math.radians(a))
            box(0.04 if chunky else 0.03, 0.04 if chunky else 0.03, 0.52, 0.3, post, bevel=0.012).location = (x, y, 0.3)




CREAM, PINK, BLUE, NAVY, BUTTER, SAGE = '#f1e9de', '#f2899f', '#4fa9e0', '#2f4e77', '#f2db8a', '#a9d39a'


SAND, SLATE, BRONZE, MOSS = '#dccbb4', '#8a929e', '#b0793a', '#7fa65a'


SPRITES = {
    # menu art (not part of any world)
    'calendar': bake_calendar,
    'flame': bake_flame,
    **{f'medal_{k}': (lambda k=k: bake_medal(k)) for k in MEDALS},
    'beetle': bake_beetle,
    'trophy': bake_trophy,
    'event_pumpkin': bake_event_pumpkin,
    'event_snow': bake_event_snow,
    'event_blossom': bake_event_blossom,
    'event_sunny': bake_event_sunny,
    # U-1: every world's board pieces are added in main (world_art.py imports
    # this module for its helpers, so it can't be imported at load time)
}


def pack():
    """Packs every rendered sprite (all RESxRES) into a square-ish grid atlas."""
    names = sorted(n[:-4] for n in os.listdir(TMP) if n.endswith('.png'))
    if HD:  # U-1: HD and Ultra ship one page per world (+ base): each stays far inside 4096 px
        groups = {}
        for n in names:
            groups.setdefault(uhd_group(n), []).append(n)
        for g, ns in sorted(groups.items()):
            pack_sheet(ns, f'{ATLAS}_{g}', square=True)
        return
    pack_sheet(names, ATLAS, square=not HD)


def pack_sheet(names, atlas_name, square):
    from PIL import Image
    cols = math.ceil(math.sqrt(len(names)))
    if not square:
        cols = 4096 // (RES + 4)  # fill the width so the sheet stays within 4096 px
    rows = math.ceil(len(names) / cols)
    pad = 2
    cell = RES + pad * 2
    atlas = Image.new('RGBA', (cols * cell, rows * cell), (0, 0, 0, 0))
    frames = {}
    for i, n in enumerate(names):
        im = Image.open(os.path.join(TMP, n + '.png')).convert('RGBA')
        x, y = (i % cols) * cell + pad, (i // cols) * cell + pad
        atlas.paste(im, (x, y))
        frames[n] = [x, y, RES, RES]
    os.makedirs(OUT_DIR, exist_ok=True)
    # E-9: shipped as LOSSLESS WebP (pixel-identical to the PNG, a third smaller)
    atlas.save(os.path.join(OUT_DIR, atlas_name + '.webp'), 'WEBP', lossless=True, quality=100, method=6, exact=True)
    with open(os.path.join(OUT_DIR, atlas_name + '.json'), 'w') as f:
        json.dump({'tile': RES, 'frames': frames}, f, indent=1, sort_keys=True)
    print(f'{atlas_name} {atlas.size[0]}x{atlas.size[1]} with {len(names)} sprites')


if __name__ == '__main__':
    import world_art  # U-1
    SPRITES.update(world_art.sprites())
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    for name, fn in SPRITES.items():
        if not only or any(name.startswith(o) for o in only):
            fn()
    pack()
