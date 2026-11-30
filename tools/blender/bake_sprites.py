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


def uhd_group(n):
    for p in ('glass_', 'clay_', 'stone_'):
        if n.startswith(p):
            return p[:-1]
    if n.startswith('tube_'):
        for t in ('matte', 'stone', 'gloss'):
            if n.endswith('_' + t):
                return 'tube_' + t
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


def bake_track(shape, lit):
    reset(sun_tilt_deg=0, sun_strength=1.9, ambient=0.45)
    shadow_catcher(0)
    m = mat('lit', '#21a9c7', rough=0.25, coat=1.0) if lit else mat('off', '#c9c3e6', rough=0.5, coat=0.4)
    for pts in TRACK_SHAPES[shape]:
        # flatten the tube a little: candy pipe pressed into the tile
        o = tube(pts, TRACK_R, m, z=0.06)
        o.scale = (1, 1, 0.55)
    render(f'track_{shape}_{"lit" if lit else "off"}')


# ===== G-3: BOARD THEMES — neutral (white) pieces the game tints =====
# Each material is rendered WHITE so the game can tint it to any colour with a
# modulate blend (like the snake ball): one bake serves every theme and every
# colour a player picks. Tubes are full round pipes (soft toy plastic, speckled
# stone, glossy candy); the slab is a chunky soft tile.
def neutral_mat(kind):
    if kind == 'gloss':
        return mat('gloss', '#ffffff', rough=0.22, coat=1.0)
    if kind == 'matte':
        return mat('matte', '#ffffff', rough=0.62, coat=0.15)
    # stone: white terrazzo with two sizes of darker speckles
    m = bpy.data.materials.new('stone')
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    p.inputs['Roughness'].default_value = 0.85
    tc = nt.nodes.new('ShaderNodeTexCoord')
    mix = None
    for scale, lo, hi, dark in ((34.0, 0.13, 0.19, '#6e6358'), (90.0, 0.10, 0.16, '#8d8379'), (14.0, 0.0, 0.9, '#e9e4dd')):
        v = nt.nodes.new('ShaderNodeTexVoronoi')
        v.inputs['Scale'].default_value = scale
        v.inputs['Randomness'].default_value = 1.0
        nt.links.new(tc.outputs['Object'], v.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].position = lo
        ramp.color_ramp.elements[0].color = hexcol(dark)
        ramp.color_ramp.elements[1].position = hi
        ramp.color_ramp.elements[1].color = hexcol('#ffffff')
        nt.links.new(v.outputs['Distance'], ramp.inputs['Fac'])
        if mix is None:
            mix = ramp
        else:
            mul = nt.nodes.new('ShaderNodeMix')
            mul.data_type = 'RGBA'
            mul.blend_type = 'MULTIPLY'
            mul.inputs['Factor'].default_value = 1.0
            nt.links.new(mix.outputs['Result'] if 'Result' in mix.outputs else mix.outputs['Color'], mul.inputs['A'])
            nt.links.new(ramp.outputs['Color'], mul.inputs['B'])
            mix = mul
    out = mix.outputs['Result'] if 'Result' in mix.outputs else mix.outputs['Color']
    nt.links.new(out, p.inputs['Base Color'])
    return m


def bake_tube(shape, kind):
    # dimmer than the candy bake: a white pipe must never clip to flat white, or
    # the tinted tube loses its roundness (top ~90 %, flanks falling to ~45 %)
    # neutral white light (a tinted world would tint every theme); top ~96 %
    reset(sun_tilt_deg=0, sun_strength=1.4, ambient=0.4, world_col='#ffffff')
    shadow_catcher(0)
    m = neutral_mat(kind)
    for pts in TRACK_SHAPES[shape]:
        o = tube(pts, 0.135, m, z=0.12)
        o.scale = (1, 1, 0.82)  # round toy pipes, barely pressed
    render(f'tube_{shape}_{kind}')


def bake_slab_soft():
    reset(sun_tilt_deg=14, sun_strength=1.45, ambient=0.5, world_col='#ffffff')
    shadow_catcher(0)
    box(0.88, 0.88, 0.17, 0.085, mat('soft', '#ffffff', rough=0.7, coat=0.1), bevel=0.13)
    render('slab_soft')


def bake_slab(name, color, lip):
    reset(sun_tilt_deg=14, sun_strength=1.9, ambient=0.4)
    shadow_catcher(0)
    box(0.9, 0.9, 0.14, 0.07, mat(name, color, rough=0.55, coat=0.3), bevel=0.11)
    render('slab_' + name)


def bake_snake_ball():
    reset(sun_tilt_deg=30, sun_strength=2.4, ambient=0.45)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.42, location=(0, 0, 0.42), segments=48, ring_count=24)
    o = smooth(bpy.context.active_object)
    o.data.materials.append(mat('ball', '#ffffff', rough=0.35, coat=0.8))
    render('snake_ball')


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


def bake_star():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.2, ambient=0.4)
    shadow_catcher(0)
    star_mesh(0.34, 0.16, 0.12, mat('gold', '#ffc93c', rough=0.25, coat=1.0, emission='#ffb300', emit_strength=0.15), 0.12)
    render('star')


def bake_rock():
    reset(tilt_deg=22, sun_tilt_deg=30)
    shadow_catcher(0)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.3, location=(0, 0.02, 0.14))
    o = bpy.context.active_object
    o.scale = (1.15, 0.9, 0.75)
    for i, v in enumerate(o.data.vertices):  # deterministic lumps
        k = 1 + 0.08 * math.sin(i * 12.9898) * math.cos(i * 78.233)
        v.co = v.co * k
    smooth(o, subsurf=1)
    o.data.materials.append(mat('rock', '#9aa3ba', rough=0.8))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, location=(-0.12, 0.06, 0.3))
    moss = bpy.context.active_object
    moss.scale = (1.4, 1.0, 0.35)
    smooth(moss).data.materials.append(mat('moss', '#7cc35a', rough=0.9))
    render('rock')


def bake_critter():
    reset(tilt_deg=22, sun_tilt_deg=30)
    shadow_catcher(0)
    body = mat('critter', '#8c9be0', rough=0.6, coat=0.3)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.3, location=(0, 0, 0.2))
    o = smooth(bpy.context.active_object)
    o.scale = (1.1, 0.9, 0.7)
    o.data.materials.append(body)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(sx * 0.17, 0.12, 0.38))
        smooth(bpy.context.active_object).data.materials.append(body)
    belly = mat('belly', '#c8d0f5', rough=0.7)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.16, location=(0, -0.14, 0.17))
    b = smooth(bpy.context.active_object)
    b.scale = (1.2, 0.7, 0.8)
    b.data.materials.append(belly)
    render('critter')


def bake_signpost():
    reset(tilt_deg=50, sun_tilt_deg=30)
    shadow_catcher(0)
    wood = mat('wood', '#8a6a4b', rough=0.7)
    dark = mat('wood2', '#6b4f36', rough=0.8)
    box(0.07, 0.07, 0.36, 0.18, dark, bevel=0.015)
    sign = box(0.56, 0.07, 0.26, 0.42, wood, bevel=0.03)
    sign.location = (0, -0.04, 0.42)
    render('signpost')


def bake_flag():
    reset(tilt_deg=40, sun_tilt_deg=30)
    shadow_catcher(0)
    box(0.04, 0.04, 0.62, 0.31, mat('pole', '#2b3247', rough=0.4), bevel=0.012)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.05, location=(0, 0, 0.64))
    smooth(bpy.context.active_object).data.materials.append(mat('knob', '#ffc93c', rough=0.3, coat=1))
    verts = [(0.02, 0, 0.62), (0.4, 0.02, 0.48), (0.02, 0, 0.34)]
    me = bpy.data.meshes.new('cloth')
    me.from_pydata(verts, [], [(0, 1, 2)])
    cl = link(bpy.data.objects.new('cloth', me))
    cl.modifiers.new('solid', 'SOLIDIFY').thickness = 0.02
    cl.data.materials.append(mat('cloth', '#ff6b8b', rough=0.5))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=0.04, location=(0, 0, 0.02))
    smooth(bpy.context.active_object, bevel=0.015).data.materials.append(mat('base', '#e9d3b0', rough=0.6))
    render('flag')


def bake_burrow():
    reset(sun_tilt_deg=20)
    shadow_catcher(0)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.25, minor_radius=0.075, location=(0, 0, 0.03))
    rim = smooth(bpy.context.active_object)
    rim.scale = (1.15, 0.95, 0.6)
    rim.data.materials.append(mat('rim', '#9c7a55', rough=0.8))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.24, depth=0.01, location=(0, 0, 0.005))
    hole = bpy.context.active_object
    hole.scale = (1.15, 0.95, 1)
    hole.data.materials.append(mat('hole', '#2a1c12', rough=1.0))
    render('burrow')


def bake_portal():
    reset(sun_tilt_deg=10)
    shadow_catcher(0)
    glow = mat('portal', '#a35cf0', rough=0.2, coat=1.0, emission='#c58cff', emit_strength=0.6)
    for r, mr, z in ((0.33, 0.045, 0.03), (0.23, 0.035, 0.05), (0.13, 0.03, 0.07)):
        bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=mr, location=(0, 0, z))
        smooth(bpy.context.active_object).data.materials.append(glow)
    render('portal')


def bake_key():
    reset(tilt_deg=15, sun_tilt_deg=30)
    shadow_catcher(0)
    gold = mat('key', '#f59e2e', rough=0.25, coat=1.0, metallic=0.3)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.11, minor_radius=0.035, location=(-0.14, 0, 0.05))
    smooth(bpy.context.active_object).data.materials.append(gold)
    box(0.3, 0.06, 0.05, 0.05, gold, bevel=0.015).location = (0.09, 0, 0.05)
    box(0.05, 0.1, 0.05, 0.05, gold, bevel=0.012).location = (0.2, -0.06, 0.05)
    render('key')


def bake_lock():
    reset(tilt_deg=45, sun_tilt_deg=30)
    shadow_catcher(0)
    gold = mat('lock', '#f59e2e', rough=0.3, coat=1.0, metallic=0.3)
    box(0.4, 0.16, 0.32, 0.16, gold, bevel=0.05)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.12, minor_radius=0.04, location=(0, 0, 0.34))
    sh = smooth(bpy.context.active_object)
    sh.rotation_euler = (math.radians(90), 0, 0)
    sh.data.materials.append(mat('shackle', '#c9cdd8', rough=0.25, metallic=0.8))
    render('lock')


def bake_restpad():
    reset(sun_tilt_deg=18)
    shadow_catcher(0)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.3, minor_radius=0.07, location=(0, 0, 0.035))
    t = smooth(bpy.context.active_object)
    t.scale = (1, 1, 0.5)
    t.data.materials.append(mat('pad', '#ffb3d1', rough=0.6, coat=0.4))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.3, depth=0.02, location=(0, 0, 0.01))
    bpy.context.active_object.data.materials.append(mat('padin', '#ffd6e6', rough=0.8))
    render('restpad')


# ===== F-10: DAILY PUZZLE ART =====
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
def bake_apple():
    reset(tilt_deg=28, sun_tilt_deg=30, sun_strength=2.3, ambient=0.42)
    shadow_catcher(0)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.26, location=(0, 0, 0.24), segments=48, ring_count=24)
    o = bpy.context.active_object
    for v in o.data.vertices:  # apple shape: dimpled top, slightly narrower bottom
        r = math.hypot(v.co.x, v.co.y)
        if v.co.z > 0:
            v.co.z -= 0.09 * math.exp(-(r / 0.08) ** 2)
        else:
            v.co.x *= 0.92
            v.co.y *= 0.92
    o.scale = (1.05, 1.05, 0.92)
    smooth(o).data.materials.append(mat('apple', '#ff4d6d', rough=0.2, coat=1.0))
    stem = box(0.03, 0.03, 0.14, 0.5, mat('stem', '#7a5230', rough=0.7), bevel=0.01)
    stem.rotation_euler = (0, math.radians(12), 0)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.1, location=(0.1, 0.0, 0.5))
    leaf = smooth(bpy.context.active_object)
    leaf.scale = (1.1, 0.5, 0.18)
    leaf.rotation_euler = (0, math.radians(-25), math.radians(15))
    leaf.data.materials.append(mat('leaf', '#5ccf6a', rough=0.4, coat=0.6))
    render('pickup_apple')


def bake_hourglass():
    reset(tilt_deg=40, sun_tilt_deg=30, sun_strength=2.2, ambient=0.45)
    bpy.context.scene.camera.data.ortho_scale = 1.35  # tall piece: frame it whole
    bpy.context.scene.camera.location.z += 0.25
    bpy.context.scene.camera.location.y += 0.2
    shadow_catcher(0)
    wood = mat('hg_wood', '#b07a4a', rough=0.5, coat=0.4)
    glass = mat('hg_glass', '#d8f3ff', rough=0.05, coat=1.0)
    glass.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.25
    sand = mat('hg_sand', '#ffc93c', rough=0.5, emission='#ffb300', emit_strength=0.5)
    for z in (0.03, 0.57):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.2, depth=0.05, location=(0, 0, z), vertices=48)
        smooth(bpy.context.active_object, bevel=0.012).data.materials.append(wood)
    for z, flip in ((0.17, False), (0.43, True)):  # two glass bulbs meeting at the waist
        bpy.ops.mesh.primitive_cone_add(radius1=0.15, radius2=0.025, depth=0.26, location=(0, 0, z), vertices=48)
        c = smooth(bpy.context.active_object)
        if flip:
            c.rotation_euler = (math.radians(180), 0, 0)
        c.data.materials.append(glass)
    bpy.ops.mesh.primitive_cone_add(radius1=0.12, radius2=0.0, depth=0.12, location=(0, 0, 0.11), vertices=32)
    smooth(bpy.context.active_object).data.materials.append(sand)  # sand heap below
    bpy.ops.mesh.primitive_cone_add(radius1=0.075, radius2=0.025, depth=0.07, location=(0, 0, 0.35), vertices=32)
    sb = smooth(bpy.context.active_object)
    sb.rotation_euler = (math.radians(180), 0, 0)
    sb.data.materials.append(sand)  # what is left above
    for a in (0, 120, 240):
        x, y = 0.17 * math.cos(math.radians(a)), 0.17 * math.sin(math.radians(a))
        post = box(0.03, 0.03, 0.52, 0.3, wood, bevel=0.008)
        post.location = (x, y, 0.3)
    render('pickup_hourglass')


# ===== E-7: REWIND SHELL =====
# A spiral seashell: crossing it stores one step back (rewind) for the level.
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


def bake_shell():
    reset(tilt_deg=30, sun_tilt_deg=30, sun_strength=2.2, ambient=0.45)
    shadow_catcher(0)
    spiral_shell(mat('shell_a', '#ff8fb1', rough=0.2, coat=1.0), mat('shell_b', '#ffe3ec', rough=0.25, coat=1.0))
    render('pickup_shell')


def bake_bubble():
    reset(tilt_deg=20, sun_tilt_deg=30, sun_strength=2.0, ambient=0.5)
    shadow_catcher(0)
    film = mat('bubble', '#8fe9ff', rough=0.02, coat=1.0, emission='#c9b6ff', emit_strength=0.35)
    film.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.3
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.24, location=(0, 0, 0.26), segments=64, ring_count=32)
    smooth(bpy.context.active_object).data.materials.append(film)
    core = mat('bubble_core', '#3df2ff', rough=0.2, emission='#3df2ff', emit_strength=0.5)
    core.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.35
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=(0, 0, 0.26), segments=48, ring_count=24)
    smooth(bpy.context.active_object).data.materials.append(core)
    hl_m = mat('bubble_hl', '#ffffff', emission='#ffffff', emit_strength=1.2)
    for (x, y, z, r, sx) in ((-0.09, -0.16, 0.38, 0.05, 1.5), (0.1, -0.18, 0.18, 0.025, 1.0)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(x, y, z))
        hl = smooth(bpy.context.active_object)
        hl.scale = (sx, 0.6, 0.8)
        hl.data.materials.append(hl_m)
    render('pickup_bubble')


# ===== F-13: BOSS FINALE ART =====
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
def glass_mat(name, tint='#ffffff', frost=0.06, emission=None, strength=0.0, trans=0.85):
    m = mat(name, tint, rough=frost, coat=1.0, emission=emission, emit_strength=strength)
    p = m.node_tree.nodes['Principled BSDF']
    if 'Transmission Weight' in p.inputs:
        p.inputs['Transmission Weight'].default_value = trans
    p.inputs['IOR'].default_value = 1.45
    return m


def clay_mat(name, color):
    m = mat(name, color, rough=0.82)
    p = m.node_tree.nodes['Principled BSDF']
    if 'Subsurface Weight' in p.inputs:
        p.inputs['Subsurface Weight'].default_value = 0.12
    return m


def stone_mat(name, color, rough=0.85, metallic=0.0):
    """The speckled terrazzo of the stone tubes, in a colour."""
    m = neutral_mat('stone')
    m.name = name
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metallic
    src = p.inputs['Base Color'].links[0].from_socket
    mul = nt.nodes.new('ShaderNodeMix')
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs['Factor'].default_value = 1.0
    nt.links.new(src, mul.inputs['A'])
    mul.inputs['B'].default_value = hexcol(color)
    nt.links.new(mul.outputs['Result'], p.inputs['Base Color'])
    return m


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


# ---- Glass: crystal and frosted glass, a mint glow ----------------------------
MINT, SMOKE = '#3ce0a8', '#2b3457'


def glass_snake_ball():
    reset(sun_tilt_deg=30, sun_strength=2.4, ambient=0.5, world_col='#ffffff')
    sphere(0.42, (0, 0, 0.42), glass_mat('bead', '#ffffff', frost=0.02, trans=0.95))
    # a deeper core inside a clear shell: tinted, the bead glows lighter at its rim
    sphere(0.24, (0, 0, 0.42), mat('beadcore', '#9a9a9a', rough=0.25, coat=1.0))
    render('glass_snake_ball')


def glass_burrow():
    reset(sun_tilt_deg=20, ambient=0.5)
    shadow_catcher(0)
    torus(0.25, 0.07, (0, 0, 0.04), glass_mat('ring', '#dce6ff', frost=0.25), scale=(1.15, 0.95, 0.6))
    torus(0.2, 0.018, (0, 0, 0.06), mat('mint', MINT, rough=0.2, emission=MINT, emit_strength=1.5), scale=(1.15, 0.95, 1))
    cyl(0.24, 0.01, (0, 0, 0.005), mat('hole', '#141a2e', rough=0.4, coat=1), scale=(1.15, 0.95, 1))
    render('glass_burrow')


def glass_flag():
    reset(tilt_deg=40, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    cyl(0.018, 0.62, (0, 0, 0.31), glass_mat('rod', '#ffffff', frost=0.03))
    sphere(0.055, (0, 0, 0.65), glass_mat('gem', MINT, frost=0.02, emission=MINT, strength=0.6))
    pennant(glass_mat('pane', '#bff3e0', frost=0.3, trans=0.6), thick=0.025)
    cyl(0.13, 0.04, (0, 0, 0.02), glass_mat('foot', '#dce6ff', frost=0.3), bevel=0.015)
    render('glass_flag')


def glass_star():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.4, ambient=0.5)
    shadow_catcher(0)
    o = star_mesh(0.35, 0.15, 0.24, glass_mat('citrine', '#ffe08a', frost=0.01, emission='#ffb300', strength=0.25, trans=0.75), 0.12)
    o.modifiers.clear()  # crisp facets: a cut crystal, not a puffy candy
    render('glass_star')


def glass_key():
    reset(tilt_deg=15, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    key_shape(glass_mat('gkey', '#bff3e0', frost=0.05, emission=MINT, strength=0.25, trans=0.7))
    render('glass_key')


def glass_lock():
    reset(tilt_deg=45, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    box(0.4, 0.16, 0.32, 0.16, glass_mat('glock', '#dce6ff', frost=0.3, trans=0.7), bevel=0.05)
    cyl(0.04, 0.17, (0, -0.075, 0.17), mat('slot', MINT, emission=MINT, emit_strength=1.2), scale=(1, 0.3, 1))
    torus(0.12, 0.035, (0, 0, 0.34), mat('chrome', '#e6ebf5', rough=0.12, metallic=1.0), rot=(math.radians(90), 0, 0))
    render('glass_lock')


def glass_portal():
    reset(sun_tilt_deg=10, ambient=0.5)
    shadow_catcher(0)
    for r, mr, z, c in ((0.34, 0.03, 0.03, '#b98cff'), (0.25, 0.025, 0.05, '#9be7ff'), (0.16, 0.02, 0.07, MINT)):
        torus(r, mr, (0, 0, z), glass_mat('pr' + c, c, frost=0.05, emission=c, strength=0.9, trans=0.5))
    cyl(0.11, 0.01, (0, 0, 0.01), mat('void', '#1a1440', emission='#6d4cff', emit_strength=0.5))
    render('glass_portal')


def glass_restpad():
    reset(sun_tilt_deg=18, ambient=0.5)
    shadow_catcher(0)
    cyl(0.31, 0.05, (0, 0, 0.025), glass_mat('pad', '#ffe1ee', frost=0.35, trans=0.6), bevel=0.02)
    torus(0.27, 0.014, (0, 0, 0.055), mat('padglow', '#ff9cc6', emission='#ff9cc6', emit_strength=1.2))
    render('glass_restpad')


def glass_pickup_apple():
    reset(tilt_deg=28, sun_tilt_deg=30, sun_strength=2.4, ambient=0.5)
    shadow_catcher(0)
    o = sphere(0.26, (0, 0, 0.24), glass_mat('gapple', '#ff6b81', frost=0.03, trans=0.65), scale=(1.05, 1.05, 0.92))
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.z -= 0.09 * math.exp(-(math.hypot(v.co.x, v.co.y) / 0.08) ** 2)
    box(0.025, 0.025, 0.14, 0.5, glass_mat('gstem', '#e0fff3', frost=0.1), bevel=0.01).rotation_euler = (0, math.radians(12), 0)
    leaf = sphere(0.1, (0.1, 0, 0.5), glass_mat('gleaf', MINT, frost=0.05, emission=MINT, strength=0.3, trans=0.6), scale=(1.1, 0.5, 0.15))
    leaf.rotation_euler = (0, math.radians(-25), math.radians(15))
    render('glass_pickup_apple')


def glass_pickup_hourglass():
    reset(tilt_deg=40, sun_tilt_deg=30, sun_strength=2.2, ambient=0.5)
    shadow_catcher(0)
    chrome = mat('hchrome', '#e6ebf5', rough=0.15, metallic=1.0)
    hourglass_frame(chrome, glass_mat('hbulb', '#ffffff', frost=0.02, trans=0.9),
                    mat('hsand', MINT, rough=0.5, emission=MINT, emit_strength=0.5), chrome)
    render('glass_pickup_hourglass')


def glass_pickup_bubble():
    reset(tilt_deg=20, sun_tilt_deg=30, sun_strength=2.0, ambient=0.55)
    shadow_catcher(0)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.25, location=(0, 0, 0.27))
    gem = bpy.context.active_object  # a cut crystal orb: flat facets, not a soap film
    gem.data.materials.append(glass_mat('orb', '#bfe9ff', frost=0.02, emission='#9be7ff', strength=0.3, trans=0.75))
    sphere(0.12, (0, 0, 0.27), mat('orbcore', MINT, emission=MINT, emit_strength=1.0))
    render('glass_pickup_bubble')


def glass_pickup_shell():
    reset(tilt_deg=30, sun_tilt_deg=30, sun_strength=2.1, ambient=0.55)
    shadow_catcher(0)
    spiral_shell(glass_mat('gshell', '#d9fff2', frost=0.03, emission=MINT, strength=0.35, trans=0.8),
                 mat('gshellcore', MINT, emission=MINT, emit_strength=0.8))
    render('glass_pickup_shell')


def glass_rock():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    for i, (x, y, h, r, lean, c) in enumerate(((0, 0.02, 0.42, 0.09, 0, '#c7b8ff'), (-0.13, -0.02, 0.28, 0.07, -18, '#a8d8ff'),
                                                (0.12, -0.04, 0.32, 0.075, 16, '#d6c8ff'), (0.03, -0.12, 0.2, 0.06, 8, '#bfe9ff'))):
        x, y, h, r = x * 1.35, y * 1.35, h * 1.3, r * 1.35
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, radius2=r * 0.25, depth=h, location=(x, y, h / 2))
        o = bpy.context.active_object  # hexagonal crystal points
        o.rotation_euler = (math.radians(lean * 0.5), math.radians(lean), i * 0.4)
        o.data.materials.append(glass_mat(f'cr{i}', c, frost=0.08, trans=0.6, emission=c, strength=0.15))
    render('glass_rock')


def glass_critter():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    jelly = glass_mat('jelly', '#9be7ff', frost=0.12, trans=0.6)
    sphere(0.3, (0, 0, 0.2), jelly, scale=(1.1, 0.9, 0.7))
    sphere(0.13, (0, 0, 0.2), mat('jcore', MINT, emission=MINT, emit_strength=0.6))  # a glowing heart
    eyes(0, -0.2, 0.3, 0.09, r=0.04)
    render('glass_critter')


def glass_signpost():
    reset(tilt_deg=50, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    cyl(0.03, 0.36, (0, 0, 0.18), mat('spost', '#e6ebf5', rough=0.15, metallic=1.0))
    box(0.56, 0.05, 0.26, 0.42, glass_mat('spane', '#dce6ff', frost=0.3, trans=0.7), bevel=0.03).location = (0, -0.04, 0.42)
    box(0.4, 0.06, 0.03, 0.42, mat('sline', MINT, emission=MINT, emit_strength=1.0), bevel=0.01).location = (0, -0.07, 0.42)
    render('glass_signpost')


# ---- Clay: chunky matte toy clay, soft pastels, cute eyes ----------------------
CREAM, PINK, BLUE, NAVY, BUTTER, SAGE = '#f1e9de', '#f2899f', '#4fa9e0', '#2f4e77', '#f2db8a', '#a9d39a'


def clay_snake_ball():
    reset(sun_tilt_deg=30, sun_strength=2.1, ambient=0.5, world_col='#ffffff')
    sphere(0.42, (0, 0, 0.36), clay_mat('cball', '#ffffff'), scale=(1, 1, 0.86))  # soft, slightly squashed
    render('clay_snake_ball')


def clay_burrow():
    reset(sun_tilt_deg=20, ambient=0.5)
    shadow_catcher(0)
    torus(0.24, 0.1, (0, 0, 0.05), clay_mat('crim', CREAM), scale=(1.15, 0.95, 0.65))
    cyl(0.2, 0.01, (0, 0, 0.005), clay_mat('chole', NAVY), scale=(1.15, 0.95, 1))
    for a in (40, 160, 280):  # three little clay pebbles on the rim
        sphere(0.035, (0.31 * math.cos(math.radians(a)), 0.25 * math.sin(math.radians(a)), 0.1), clay_mat('cp' + str(a), [PINK, BLUE, BUTTER][a // 120]))
    render('clay_burrow')


def clay_flag():
    reset(tilt_deg=40, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    cyl(0.035, 0.6, (0, 0, 0.32), clay_mat('cpole', CREAM), bevel=0.02)
    sphere(0.07, (0, 0, 0.64), clay_mat('cknob', BUTTER))
    pennant(clay_mat('ccloth', PINK), thick=0.05, x0=0.03)
    sphere(0.15, (0, 0, 0.02), clay_mat('cbase', SAGE), scale=(1, 1, 0.4))
    render('clay_flag')


def clay_star():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.1, ambient=0.5)
    shadow_catcher(0)
    o = star_mesh(0.33, 0.17, 0.16, clay_mat('cstar', '#ffcf5a'), 0.13)
    o.modifiers.clear()
    smooth(o, bevel=0.06, segments=6)  # pillowy, hand-rolled
    eyes(0, -0.11, 0.25, 0.075, r=0.045)
    render('clay_star')


def clay_key():
    reset(tilt_deg=15, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    key_shape(clay_mat('ckey', '#ffcf5a'), chunk=1.6)
    render('clay_key')


def clay_lock():
    reset(tilt_deg=45, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    box(0.42, 0.18, 0.32, 0.16, clay_mat('clock', PINK), bevel=0.09)
    torus(0.12, 0.05, (0, 0, 0.34), clay_mat('cshack', CREAM), rot=(math.radians(90), 0, 0))
    sphere(0.04, (0, -0.09, 0.17), clay_mat('chole2', NAVY), scale=(1, 0.5, 1.3))
    render('clay_lock')


def clay_portal():
    reset(sun_tilt_deg=10, ambient=0.5)
    shadow_catcher(0)
    for r, mr, z, c in ((0.32, 0.055, 0.04, '#b9a3ef'), (0.21, 0.05, 0.08, '#9cc7ef'), (0.1, 0.045, 0.12, '#f2b8d0')):
        torus(r, mr, (0, 0, z), clay_mat('cpr' + c, c), scale=(1, 1, 0.8))
    render('clay_portal')


def clay_restpad():
    reset(sun_tilt_deg=18, ambient=0.5)
    shadow_catcher(0)
    o = box(0.62, 0.62, 0.12, 0.06, clay_mat('cushion', '#ffc3d6'), bevel=0.0)
    smooth(o, subsurf=2)  # a soft cushion
    sphere(0.04, (0, 0, 0.13), clay_mat('button', '#e96f8e'), scale=(1, 1, 0.5))
    render('clay_restpad')


def clay_pickup_apple():
    reset(tilt_deg=28, sun_tilt_deg=30, sun_strength=2.1, ambient=0.5)
    shadow_catcher(0)
    o = sphere(0.26, (0, 0, 0.24), clay_mat('capple', '#f0606f'), scale=(1.08, 1.08, 0.9))
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.z -= 0.08 * math.exp(-(math.hypot(v.co.x, v.co.y) / 0.09) ** 2)
    box(0.045, 0.045, 0.12, 0.49, clay_mat('cstem', '#9a6a45'), bevel=0.02)
    leaf = sphere(0.11, (0.12, 0, 0.49), clay_mat('cleaf', SAGE), scale=(1.1, 0.6, 0.3))
    leaf.rotation_euler = (0, math.radians(-25), math.radians(15))
    eyes(0, -0.24, 0.27, 0.07, r=0.035)
    render('clay_pickup_apple')


def clay_pickup_hourglass():
    reset(tilt_deg=40, sun_tilt_deg=30, sun_strength=2.1, ambient=0.5)
    shadow_catcher(0)
    hourglass_frame(clay_mat('hcap', CREAM), clay_mat('hbulb', '#bfe0f5'), clay_mat('hsand', BUTTER), clay_mat('hpost', BLUE), cap_r=0.21, chunky=True)
    render('clay_pickup_hourglass')


def clay_pickup_bubble():
    reset(tilt_deg=20, sun_tilt_deg=30, sun_strength=2.0, ambient=0.55)
    shadow_catcher(0)
    sphere(0.25, (0, 0, 0.26), clay_mat('cbub', '#a9dcf5'))
    sphere(0.06, (-0.1, -0.17, 0.38), clay_mat('cbubhl', '#ffffff'), scale=(1.4, 0.6, 0.9))  # a pressed-on shine
    sphere(0.03, (0.04, -0.23, 0.42), clay_mat('cbubhl2', '#ffffff'))
    render('clay_pickup_bubble')


def clay_pickup_shell():
    reset(tilt_deg=30, sun_tilt_deg=30, sun_strength=2.0, ambient=0.55)
    shadow_catcher(0)
    spiral_shell(clay_mat('cshell', PINK), clay_mat('cshell2', CREAM), chunky=True)
    sphere(0.09, (0.02, -0.26, 0.1), clay_mat('csnail', BUTTER), scale=(1.1, 1.4, 0.8))  # the snail peeking out
    eyes(0.02, -0.33, 0.16, 0.05, r=0.028)
    render('clay_pickup_shell')


def clay_rock():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    sphere(0.24, (0, 0.02, 0.1), clay_mat('peb1', '#9fb0c8'), scale=(1.25, 1.0, 0.5))
    sphere(0.16, (0.03, 0.0, 0.26), clay_mat('peb2', '#c3cfdf'), scale=(1.2, 1.0, 0.55))
    sphere(0.08, (0.0, 0.0, 0.36), clay_mat('peb3', SAGE), scale=(1.2, 1.0, 0.6))  # a stacked pebble tower
    render('clay_rock')


def clay_critter():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    body = clay_mat('ccrit', '#b6a6ee')
    sphere(0.3, (0, 0, 0.2), body, scale=(1.1, 0.9, 0.72))
    for sx in (-1, 1):
        sphere(0.07, (sx * 0.18, 0.1, 0.38), body)
        sphere(0.05, (sx * 0.2, -0.22, 0.2), clay_mat('cheek' + str(sx), '#f7a8bd'), scale=(1, 0.5, 0.7))
    eyes(0, -0.22, 0.28, 0.08, r=0.045)
    render('clay_critter')


def clay_signpost():
    reset(tilt_deg=50, sun_tilt_deg=30, ambient=0.5)
    shadow_catcher(0)
    box(0.09, 0.09, 0.36, 0.18, clay_mat('cspost', '#c98f62'), bevel=0.03)
    box(0.58, 0.09, 0.28, 0.42, clay_mat('cspane', BUTTER), bevel=0.07).location = (0, -0.04, 0.42)
    render('clay_signpost')


# ---- Stone: carved speckled stone, bronze, moss --------------------------------
SAND, SLATE, BRONZE, MOSS = '#dccbb4', '#8a929e', '#b0793a', '#7fa65a'


def stone_snake_ball():
    reset(sun_tilt_deg=30, sun_strength=2.0, ambient=0.5, world_col='#ffffff')
    o = sphere(0.42, (0, 0, 0.34), neutral_mat('stone'), scale=(1, 0.94, 0.82))  # a polished pebble
    o.data.materials[0].node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.45
    render('stone_snake_ball')


def stone_burrow():
    reset(sun_tilt_deg=20, ambient=0.45)
    shadow_catcher(0)
    o = torus(0.25, 0.085, (0, 0, 0.04), stone_mat('srim', SLATE), scale=(1.15, 0.95, 0.65))
    for i, v in enumerate(o.data.vertices):  # rough-hewn
        v.co *= 1 + 0.05 * math.sin(i * 12.9898) * math.cos(i * 78.233)
    cyl(0.23, 0.01, (0, 0, 0.005), mat('shole', '#1f1a16', rough=1.0), scale=(1.15, 0.95, 1))
    sphere(0.09, (-0.2, 0.18, 0.09), mat('smoss', MOSS, rough=0.95), scale=(1.4, 0.8, 0.35))
    render('stone_burrow')


def stone_flag():
    reset(tilt_deg=40, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    for i, (r, z) in enumerate(((0.15, 0.03), (0.11, 0.08), (0.075, 0.125))):  # a little cairn
        cyl(r, 0.05, (0.01 * i, 0, z), stone_mat(f'cairn{i}', [SLATE, SAND, SLATE][i]), bevel=0.02, verts=12, scale=(1.1, 0.95, 1))
    box(0.035, 0.035, 0.52, 0.4, mat('swood', '#7a5a3c', rough=0.75), bevel=0.01)
    pennant(mat('sbanner', '#d9873b', rough=0.7), top=0.66, bottom=0.42, tip=0.38, thick=0.015)
    render('stone_flag')


def stone_star():
    reset(tilt_deg=18, sun_tilt_deg=28, sun_strength=2.3, ambient=0.45)
    shadow_catcher(0)
    star_mesh(0.34, 0.16, 0.12, stone_mat('sstar', '#e8b64a', rough=0.35, metallic=0.55), 0.12)  # gold-flecked stone
    render('stone_star')


def stone_key():
    reset(tilt_deg=15, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    key_shape(mat('bronze', BRONZE, rough=0.35, metallic=0.85), chunk=1.25)
    render('stone_key')


def stone_lock():
    reset(tilt_deg=45, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    box(0.42, 0.18, 0.32, 0.16, stone_mat('sblock', SAND), bevel=0.035)
    torus(0.12, 0.04, (0, 0, 0.34), mat('sbronze', BRONZE, rough=0.35, metallic=0.85), rot=(math.radians(90), 0, 0))
    plate = cyl(0.05, 0.03, (0, -0.095, 0.18), mat('splate', BRONZE, rough=0.35, metallic=0.85))  # bronze keyhole plate
    plate.rotation_euler = (math.radians(90), 0, 0)
    render('stone_lock')


def stone_portal():
    reset(sun_tilt_deg=10, ambient=0.45)
    shadow_catcher(0)
    torus(0.31, 0.065, (0, 0, 0.04), stone_mat('sring', SLATE), scale=(1, 1, 0.7))
    torus(0.22, 0.016, (0, 0, 0.06), mat('rune', '#b98cff', emission='#a35cf0', emit_strength=1.6))
    cyl(0.2, 0.01, (0, 0, 0.01), mat('swirl', '#2a1d4a', emission='#5b3bb5', emit_strength=0.5))
    for a in range(0, 360, 45):  # carved notches
        box(0.03, 0.06, 0.03, 0.08, stone_mat('notch' + str(a), SAND), bevel=0.008).location = (0.31 * math.cos(math.radians(a)), 0.31 * math.sin(math.radians(a)), 0.08)
    render('stone_portal')


def stone_restpad():
    reset(sun_tilt_deg=18, ambient=0.45)
    shadow_catcher(0)
    o = cyl(0.3, 0.06, (0, 0, 0.03), stone_mat('step', SAND), bevel=0.025, verts=14)
    for i, v in enumerate(o.data.vertices):
        v.co.x *= 1 + 0.04 * math.sin(i * 3.1)
    for a in (30, 150, 250):
        sphere(0.05, (0.29 * math.cos(math.radians(a)), 0.29 * math.sin(math.radians(a)), 0.05), mat('smoss2', MOSS, rough=0.95), scale=(1.5, 1, 0.5))
    render('stone_restpad')


def stone_pickup_apple():
    reset(tilt_deg=28, sun_tilt_deg=30, sun_strength=2.3, ambient=0.45)
    shadow_catcher(0)
    o = sphere(0.26, (0, 0, 0.24), stone_mat('jasper', '#c8463f', rough=0.3), scale=(1.05, 1.05, 0.92))  # polished red jasper
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.z -= 0.09 * math.exp(-(math.hypot(v.co.x, v.co.y) / 0.08) ** 2)
    box(0.03, 0.03, 0.14, 0.5, mat('sstem', BRONZE, rough=0.35, metallic=0.85), bevel=0.01).rotation_euler = (0, math.radians(12), 0)
    leaf = sphere(0.1, (0.1, 0, 0.5), stone_mat('jade', '#5fa37a', rough=0.3), scale=(1.1, 0.5, 0.18))
    leaf.rotation_euler = (0, math.radians(-25), math.radians(15))
    render('stone_pickup_apple')


def stone_pickup_hourglass():
    reset(tilt_deg=40, sun_tilt_deg=30, sun_strength=2.2, ambient=0.45)
    shadow_catcher(0)
    hourglass_frame(stone_mat('scap', SLATE), glass_mat('sbulb', '#fff7e6', frost=0.04, trans=0.85),
                    mat('ssand', '#e8c27a', rough=0.6), mat('sbpost', BRONZE, rough=0.35, metallic=0.85), chunky=True)
    render('stone_pickup_hourglass')


def stone_pickup_bubble():
    reset(tilt_deg=20, sun_tilt_deg=30, sun_strength=2.0, ambient=0.5)
    shadow_catcher(0)
    sphere(0.25, (0, 0, 0.26), stone_mat('moonstone', '#dfe9f5', rough=0.15))  # a polished moonstone
    sphere(0.255, (0, 0, 0.26), mat('sheen', '#9be7ff', rough=0.1, emission='#9be7ff', emit_strength=0.25)).data.materials[0].node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.18
    render('stone_pickup_bubble')


def stone_pickup_shell():
    reset(tilt_deg=30, sun_tilt_deg=30, sun_strength=2.2, ambient=0.45)
    shadow_catcher(0)
    spiral_shell(stone_mat('ammonite', SAND), stone_mat('ammonite2', SLATE), chunky=True)  # a fossil ammonite
    render('stone_pickup_shell')


def stone_rock():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    for i, (x, h, w) in enumerate(((-0.17, 0.46, 0.15), (0.03, 0.58, 0.17), (0.21, 0.36, 0.14))):  # standing stones
        o = box(w, w * 0.8, h, h / 2, stone_mat(f'menhir{i}', [SLATE, SAND, SLATE][i]), bevel=0.04)
        o.location = (x, 0.02 * i, h / 2)
        o.rotation_euler = (0, math.radians((i - 1) * 6), 0)
    sphere(0.08, (0.08, -0.06, 0.03), mat('smoss3', MOSS, rough=0.95), scale=(1.6, 1, 0.35))
    render('stone_rock')


def stone_critter():
    reset(tilt_deg=22, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    sphere(0.28, (0, 0.02, 0.17), stone_mat('shell', SLATE), scale=(1.15, 0.95, 0.62))  # a stone tortoise
    sphere(0.18, (0, 0.04, 0.3), mat('smoss4', MOSS, rough=0.95), scale=(1.1, 0.9, 0.35))
    sphere(0.1, (0, -0.27, 0.15), stone_mat('shead', SAND), scale=(1, 0.9, 0.85))
    eyes(0, -0.35, 0.18, 0.045, r=0.025)
    render('stone_critter')


def stone_signpost():
    reset(tilt_deg=50, sun_tilt_deg=30, ambient=0.45)
    shadow_catcher(0)
    box(0.24, 0.2, 0.08, 0.04, stone_mat('sbase', SLATE), bevel=0.02)
    box(0.5, 0.1, 0.36, 0.3, stone_mat('stablet', SAND), bevel=0.05).location = (0, 0, 0.3)
    for k in (-1, 1):
        box(0.3, 0.02, 0.02, 0.3, mat('sgroove', '#7a6a58', rough=0.9), bevel=0.005).location = (0, -0.055, 0.3 + k * 0.06)
    render('stone_signpost')


THEMED_OBJECTS = ('snake_ball', 'burrow', 'flag', 'star', 'key', 'lock', 'portal', 'restpad',
                  'pickup_apple', 'pickup_hourglass', 'pickup_bubble', 'pickup_shell', 'rock', 'critter', 'signpost')
THEMED = {f'{k}_{o}': globals()[f'{k}_{o}'] for k in ('glass', 'clay', 'stone') for o in THEMED_OBJECTS}


SPRITES = {
    **{f'track_{s}_{v}': (lambda s=s, v=v: bake_track(s, v == 'lit')) for s in TRACK_SHAPES for v in ('off', 'lit')},
    **{f'tube_{s}_{k}': (lambda s=s, k=k: bake_tube(s, k)) for s in TRACK_SHAPES for k in ('matte', 'stone', 'gloss')},
    'slab_soft': bake_slab_soft,
    'slab_cream': lambda: bake_slab('cream', '#fff6e6', None),
    'slab_fixed': lambda: bake_slab('fixed', '#ddf4e4', None),
    'slab_moss': lambda: bake_slab('moss', '#c9ebb4', None),
    'snake_ball': bake_snake_ball,
    'star': bake_star,
    'rock': bake_rock,
    'critter': bake_critter,
    'signpost': bake_signpost,
    'flag': bake_flag,
    'burrow': bake_burrow,
    'portal': bake_portal,
    'key': bake_key,
    'lock': bake_lock,
    'restpad': bake_restpad,
    'calendar': bake_calendar,
    'flame': bake_flame,
    **{f'medal_{k}': (lambda k=k: bake_medal(k)) for k in MEDALS},
    'pickup_apple': bake_apple,
    'pickup_hourglass': bake_hourglass,
    'pickup_bubble': bake_bubble,
    'pickup_shell': bake_shell,
    'beetle': bake_beetle,
    'trophy': bake_trophy,
    'event_pumpkin': bake_event_pumpkin,
    'event_snow': bake_event_snow,
    'event_blossom': bake_event_blossom,
    'event_sunny': bake_event_sunny,
    **THEMED,
}


def pack():
    """Packs every rendered sprite (all RESxRES) into a square-ish grid atlas."""
    names = sorted(n[:-4] for n in os.listdir(TMP) if n.endswith('.png'))
    if UHD:
        groups = {}
        for n in names:
            groups.setdefault(uhd_group(n), []).append(n)
        for g, ns in sorted(groups.items()):
            if g == 'tube_gloss':
                continue  # the gloss tubes are never drawn (E-13b): not shipped in Ultra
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
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    for name, fn in SPRITES.items():
        if not only or any(name.startswith(o) for o in only):
            fn()
    pack()
