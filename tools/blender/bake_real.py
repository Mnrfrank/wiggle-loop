"""M-1: the "Real" board look — photoreal sprites (marble, walnut, brass, gold).

Free and reproducible: Blender Cycles (path tracing + OpenImageDenoise) lit by a
real photo-studio HDRI, with real scanned materials from Poly Haven (CC0 — free
for any use, commercial included; https://polyhaven.com/license). The Poly Haven
files are downloaded on demand into tools/out/polyhaven (not committed).

Every sprite is named `real_` + the candy sprite it replaces (real_slab_cream,
real_track_corner_lit, real_star, ...), so the game's object-set lookup
(SpriteAtlas.resolve with objectSet 'real') finds them with no special cases.
They live in their own sheet, assets/sprites/atlas_real.* (+ atlas_real_hd.*):
the game merges it in only while the Real look is on (E-13 trimming), so
ordinary looks never pay for it. Unlike the other looks the Real pieces are
NOT tinted: their colour is their material.

Run (Python 3.13 venv with bpy==5.3.0 + pillow):
    /opt/blendenv/bin/python tools/blender/bake_real.py            # 256 px set
    WIGGLE_RES=360 /opt/blendenv/bin/python tools/blender/bake_real.py   # HD set
    /opt/blendenv/bin/python tools/blender/bake_real.py real_star  # some only
"""
import json
import math
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(__file__))
import bake_sprites as B  # noqa: E402  (shared helpers: meshes, tubes, render)
import bpy  # noqa: E402

RES = B.RES
TMP = os.path.join(B.ROOT, 'tools', 'out', 'real' + (f'_{RES}' if B.HD else ''))
B.TMP = TMP
SHEET = 'atlas_real_uhd' if B.UHD else ('atlas_real_hd' if B.HD else 'atlas_real')  # R-1: 512 px Ultra
PH = os.path.join(B.ROOT, 'tools', 'out', 'polyhaven')
SAMPLES = 160


# ---- Poly Haven (CC0) ------------------------------------------------------------
def ph_file(asset, kind):
    """Downloads one Poly Haven file (cached). kind: 'hdr' or a texture map
    ('Diffuse', 'nor_gl', 'Rough')."""
    os.makedirs(PH, exist_ok=True)
    ext = 'hdr' if kind == 'hdr' else 'jpg'
    out = os.path.join(PH, f'{asset}_{kind}.{ext}')
    if not os.path.exists(out):
        def get(url):  # Poly Haven refuses Python's default User-Agent
            return urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'wiggle-loop-sprite-bake/1.0'}), timeout=120)
        with get(f'https://api.polyhaven.com/files/{asset}') as r:
            files = json.load(r)
        url = files['hdri']['2k']['hdr']['url'] if kind == 'hdr' else files[kind]['2k']['jpg']['url']
        with get(url) as r, open(out, 'wb') as f:
            f.write(r.read())
    return out


# ---- the studio ----------------------------------------------------------------------
def studio(tilt=0.0, sun_tilt=0.0, sun=1.6, hdri=0.9):
    """A real photo studio (HDRI) + a soft key light for crisp contact shadows.
    Pieces that rotate in the game (tracks, slabs) use tilt=0 / sun_tilt=0."""
    B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt, sun_strength=sun, ambient=hdri, world_col='#ffffff')
    s = bpy.context.scene
    s.cycles.samples = SAMPLES
    try:
        s.cycles.denoiser = 'OPENIMAGEDENOISE'
    except TypeError:
        pass
    s.view_settings.view_transform = 'AgX'
    s.view_settings.look = 'AgX - Base Contrast'
    # the studio HDRI is what metals and glazes REFLECT; everything else (and
    # so the shadow catcher) sees a soft, even white fill: shadows stay small
    # and crisp, from the key light only, so they never grey out the tiles
    nt = s.world.node_tree
    bg = next(n for n in nt.nodes if n.type == 'BACKGROUND')
    out = next(n for n in nt.nodes if n.type == 'OUTPUT_WORLD')
    env = nt.nodes.new('ShaderNodeTexEnvironment')
    env.image = bpy.data.images.load(ph_file('studio_small_09', 'hdr'))
    refl = nt.nodes.new('ShaderNodeBackground')
    nt.links.new(env.outputs['Color'], refl.inputs['Color'])
    refl.inputs['Strength'].default_value = hdri
    bg.inputs['Color'].default_value = (1, 1, 1, 1)
    bg.inputs['Strength'].default_value = 0.45 * hdri
    lp = nt.nodes.new('ShaderNodeLightPath')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(lp.outputs['Is Glossy Ray'], mix.inputs['Fac'])
    nt.links.new(bg.outputs['Background'], mix.inputs[1])
    nt.links.new(refl.outputs['Background'], mix.inputs[2])
    nt.links.new(mix.outputs['Shader'], out.inputs['Surface'])
    return s


def principled(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')


def metal(name, col, rough, emit=0.0):
    m, p = principled(name)
    p.inputs['Base Color'].default_value = (*col, 1)
    p.inputs['Metallic'].default_value = 1.0
    p.inputs['Roughness'].default_value = rough
    if emit:
        p.inputs['Emission Color'].default_value = (*col, 1)
        p.inputs['Emission Strength'].default_value = emit
    return m


BRASS = (0.78, 0.58, 0.32)
GOLD = (1.0, 0.71, 0.29)
BRONZE = (0.55, 0.33, 0.18)
STEEL = (0.62, 0.63, 0.66)


def brass(name='brass', rough=0.3):
    return metal(name, BRASS, rough)


def gold(name='gold', rough=0.12, emit=0.06):
    return metal(name, GOLD, rough, emit)


def scanned(name, asset, scale=1.0, tint=None, rough_mul=1.0):
    """A Poly Haven scanned PBR material (colour, roughness, normal maps)."""
    m, p = principled(name)
    t = m.node_tree
    tc = t.nodes.new('ShaderNodeTexCoord')
    mp = t.nodes.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (scale, scale, scale)
    t.links.new(tc.outputs['UV'], mp.inputs['Vector'])

    def img(kind, non_color=False):
        n = t.nodes.new('ShaderNodeTexImage')
        n.image = bpy.data.images.load(ph_file(asset, kind))
        if non_color:
            n.image.colorspace_settings.name = 'Non-Color'
        t.links.new(mp.outputs['Vector'], n.inputs['Vector'])
        return n

    d = img('Diffuse')
    if tint:
        mix = t.nodes.new('ShaderNodeMix')
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs['Factor'].default_value = 1.0
        mix.inputs['B'].default_value = (*tint, 1)
        t.links.new(d.outputs['Color'], mix.inputs['A'])
        t.links.new(mix.outputs['Result'], p.inputs['Base Color'])
    else:
        t.links.new(d.outputs['Color'], p.inputs['Base Color'])
    r = img('Rough', True)
    if rough_mul != 1.0:
        mul = t.nodes.new('ShaderNodeMath')
        mul.operation = 'MULTIPLY'
        mul.inputs[1].default_value = rough_mul
        t.links.new(r.outputs['Color'], mul.inputs[0])
        t.links.new(mul.outputs['Value'], p.inputs['Roughness'])
    else:
        t.links.new(r.outputs['Color'], p.inputs['Roughness'])
    nm = t.nodes.new('ShaderNodeNormalMap')
    t.links.new(img('nor_gl', True).outputs['Color'], nm.inputs['Color'])
    t.links.new(nm.outputs['Normal'], p.inputs['Normal'])
    return m, p


def walnut(name='walnut', scale=1.0, coat=0.25):
    m, p = scanned(name, 'fine_grained_wood', scale, tint=(0.62, 0.4, 0.26), rough_mul=1.3)
    p.inputs['Coat Weight'].default_value = coat  # oiled, lightly lacquered
    p.inputs['Coat Roughness'].default_value = 0.3
    return m


def velvet(name, tint):
    m, p = scanned(name, 'velour_velvet', 2.0, tint=tint)
    p.inputs['Sheen Weight'].default_value = 0.8
    return m


def marble(name, base, vein, seed=0.0, vein_w=0.1, coat=0.8):
    """Polished marble: turbulent waves of veins under a glass-smooth coat."""
    m, p = principled(name)
    t = m.node_tree
    tc = t.nodes.new('ShaderNodeTexCoord')
    mp = t.nodes.new('ShaderNodeMapping')
    mp.inputs['Location'].default_value = (seed, seed * 0.7, 0)
    t.links.new(tc.outputs['Object'], mp.inputs['Vector'])
    noise = t.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 3.0
    noise.inputs['Detail'].default_value = 14
    noise.inputs['Roughness'].default_value = 0.62
    noise.inputs['Distortion'].default_value = 2.2
    t.links.new(mp.outputs['Vector'], noise.inputs['Vector'])
    wave = t.nodes.new('ShaderNodeTexWave')
    wave.inputs['Scale'].default_value = 2.4
    wave.inputs['Distortion'].default_value = 7.5
    wave.inputs['Detail'].default_value = 12
    wave.inputs['Detail Roughness'].default_value = 0.7
    t.links.new(noise.outputs['Color'], wave.inputs['Vector'])
    ramp = t.nodes.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (*vein, 1)
    e[1].position, e[1].color = vein_w, (*base, 1)
    t.links.new(wave.outputs['Fac'], ramp.inputs['Fac'])
    # a second, fainter layer of hairline veins
    fine = t.nodes.new('ShaderNodeTexWave')
    fine.inputs['Scale'].default_value = 7.0
    fine.inputs['Distortion'].default_value = 12
    fine.inputs['Detail'].default_value = 8
    t.links.new(noise.outputs['Color'], fine.inputs['Vector'])
    framp = t.nodes.new('ShaderNodeValToRGB')
    f = framp.color_ramp.elements
    f[0].position, f[0].color = 0.0, (0.55, 0.55, 0.55, 1)
    f[1].position, f[1].color = 0.04, (1, 1, 1, 1)
    t.links.new(fine.outputs['Fac'], framp.inputs['Fac'])
    mul = t.nodes.new('ShaderNodeMix')
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs['Factor'].default_value = 0.55
    t.links.new(ramp.outputs['Color'], mul.inputs['A'])
    t.links.new(framp.outputs['Color'], mul.inputs['B'])
    t.links.new(mul.outputs['Result'], p.inputs['Base Color'])
    p.inputs['Roughness'].default_value = 0.22
    p.inputs['Coat Weight'].default_value = coat
    p.inputs['Coat Roughness'].default_value = 0.12
    p.inputs['Subsurface Weight'].default_value = 0.12
    p.inputs['Subsurface Radius'].default_value = (0.3, 0.3, 0.3)
    return m


def glossy(name, col, rough=0.2, coat=1.0, sss=0.0):
    m, p = principled(name)
    p.inputs['Base Color'].default_value = (*col, 1)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Coat Weight'].default_value = coat
    p.inputs['Coat Roughness'].default_value = 0.05
    if sss:
        p.inputs['Subsurface Weight'].default_value = sss
    return m


def glass(name, tint=(1, 1, 1), film=0.0):
    m, p = principled(name)
    p.inputs['Base Color'].default_value = (*tint, 1)
    p.inputs['Roughness'].default_value = 0.0
    p.inputs['Transmission Weight'].default_value = 1.0
    p.inputs['IOR'].default_value = 1.45
    if film and 'Thin Film Thickness' in p.inputs:
        p.inputs['Thin Film Thickness'].default_value = film  # soap-bubble colours
        p.inputs['IOR'].default_value = 1.02
    return m


def uv_box(o, size):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.cube_project(cube_size=size)
    bpy.ops.object.mode_set(mode='OBJECT')
    return o


# ---- the board: slabs, tray, tracks ------------------------------------------------------
def slab(name, material):
    studio(sun_tilt=14, sun=1.75, hdri=0.65)
    B.shadow_catcher(0)
    B.box(0.9, 0.9, 0.14, 0.07, material(), bevel=0.06)  # made after the scene reset
    B.render(name)


def bake_tray():
    """A seamless square of oiled walnut, seen straight down (the game tiles it
    across the tray)."""
    studio(sun_tilt=35, sun=1.7, hdri=0.9)  # raking light shows the grain; matte oil, no coat glare
    s = bpy.context.scene
    s.render.film_transparent = False
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0))
    o = bpy.context.active_object
    o.data.materials.append(walnut('tray_walnut', 1.0, coat=0.0))
    B.render('real_tray')
    s.render.film_transparent = True


def bake_track(shape, lit):
    studio(sun_tilt=0, sun=1.2, hdri=0.95)
    B.shadow_catcher(0)
    # loose: dark antique brass, satin; joined: bright polished gold (also brighter, not hue alone)
    m = gold('lit_gold', 0.1, 0.12) if lit else metal('off_brass', (0.42, 0.32, 0.2), 0.42)
    for pts in B.TRACK_SHAPES[shape]:
        o = B.tube(pts, 0.11, m, z=0.13)
        o.data.bevel_resolution = 10
        o.data.twist_mode = 'MINIMUM'
    B.render(f'real_track_{shape}_{"lit" if lit else "off"}')


# ---- objects (G-3b's set, in real materials) -------------------------------------------------
def obj(tilt=22, sun_tilt=30):
    studio(tilt=tilt, sun_tilt=sun_tilt, sun=1.5, hdri=0.9)
    B.shadow_catcher(0)


def real_snake_ball():
    studio(sun_tilt=30, sun=1.4, hdri=0.9)
    # white glazed porcelain (the game tints it with the skin's colour)
    B.sphere(0.42, (0, 0, 0.42), glossy('porcelain', (0.92, 0.92, 0.92), rough=0.25, coat=1.0, sss=0.15), seg=96)
    B.render('real_snake_ball')


def real_burrow():
    obj(tilt=0, sun_tilt=20)
    B.torus(0.27, 0.07, (0, 0, 0.04), walnut('rim', 3.0), scale=(1.1, 0.95, 0.65))
    B.torus(0.21, 0.012, (0, 0, 0.075), brass('inlay', 0.2), scale=(1.1, 0.95, 1))
    B.cyl(0.25, 0.01, (0, 0, 0.005), velvet('hole', (0.05, 0.04, 0.035)), scale=(1.1, 0.95, 1))
    B.render('real_burrow')


def real_flag():
    obj(tilt=40)
    B.cyl(0.13, 0.05, (0, 0, 0.025), marble('fbase', (0.92, 0.91, 0.88), (0.35, 0.35, 0.37)), bevel=0.015)
    B.cyl(0.018, 0.62, (0, 0, 0.34), brass('pole', 0.25))
    B.sphere(0.045, (0, 0, 0.66), gold('knob', 0.1, 0.1))
    silk, p = principled('silk')
    p.inputs['Base Color'].default_value = (0.42, 0.01, 0.025, 1)
    p.inputs['Roughness'].default_value = 0.4
    p.inputs['Sheen Weight'].default_value = 0.4
    cl = B.pennant(silk, top=0.63, bottom=0.36, tip=0.42, thick=0.012)
    w = cl.modifiers.new('wave', 'WAVE')
    w.height, w.width, w.speed = 0.02, 0.18, 0
    B.render('real_flag')


def real_star():
    obj(tilt=18, sun_tilt=28)
    # faceted, domed gold: its sloped faces catch the studio light from any side
    B.star_mesh(0.34, 0.15, 0.13, gold('star', 0.16, 0.12), 0.13)
    B.render('real_star')


def real_key():
    obj(tilt=15)
    B.key_shape(brass('key', 0.22))
    B.render('real_key')


def real_lock():
    obj(tilt=45)
    B.box(0.4, 0.16, 0.32, 0.16, brass('lockbody', 0.25), bevel=0.05)
    B.torus(0.12, 0.035, (0, 0, 0.34), metal('shackle', STEEL, 0.18), rot=(math.radians(90), 0, 0))
    B.cyl(0.035, 0.02, (0, -0.085, 0.17), metal('keyhole', (0.05, 0.05, 0.05), 0.4), scale=(1, 1, 1)).rotation_euler = (math.radians(90), 0, 0)
    B.render('real_lock')


def real_portal():
    obj(tilt=0, sun_tilt=10)
    obsidian = glossy('obsidian', (0.015, 0.015, 0.02), rough=0.08, coat=1.0)
    B.torus(0.33, 0.05, (0, 0, 0.035), obsidian)
    B.torus(0.26, 0.012, (0, 0, 0.07), gold('pinlay', 0.1, 0.1))
    B.cyl(0.28, 0.01, (0, 0, 0.01), metal('void', (0.25, 0.1, 0.45), 0.25, emit=1.2))
    B.torus(0.16, 0.03, (0, 0, 0.04), obsidian)
    B.render('real_portal')


def real_restpad():
    obj(tilt=0, sun_tilt=18)
    pad = velvet('pad', (0.08, 0.32, 0.2))
    B.torus(0.3, 0.075, (0, 0, 0.04), pad, scale=(1, 1, 0.55))
    B.cyl(0.3, 0.03, (0, 0, 0.015), pad)
    B.torus(0.31, 0.01, (0, 0, 0.075), gold('piping', 0.15, 0.05))
    B.render('real_restpad')


def real_pickup_apple():
    obj(tilt=28)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.26, location=(0, 0, 0.24), segments=96, ring_count=48)
    o = bpy.context.active_object
    for v in o.data.vertices:
        r = math.hypot(v.co.x, v.co.y)
        if v.co.z > 0:
            v.co.z -= 0.09 * math.exp(-(r / 0.08) ** 2)
        else:
            v.co.x *= 0.92
            v.co.y *= 0.92
    o.scale = (1.05, 1.05, 0.92)
    skin = glossy('appleskin', (0.42, 0.02, 0.03), rough=0.18, coat=0.9, sss=0.2)
    B.smooth(o).data.materials.append(skin)
    stem = B.box(0.025, 0.025, 0.14, 0.5, walnut('stem', 4.0), bevel=0.008)
    stem.rotation_euler = (0, math.radians(12), 0)
    leaf = B.sphere(0.1, (0.1, 0.0, 0.5), glossy('leaf', (0.08, 0.3, 0.05), rough=0.35, coat=0.5, sss=0.3), scale=(1.1, 0.5, 0.15))
    leaf.rotation_euler = (0, math.radians(-25), math.radians(15))
    B.render('real_pickup_apple')


def real_pickup_hourglass():
    obj(tilt=40)
    sand, p = principled('sand')
    p.inputs['Base Color'].default_value = (0.85, 0.62, 0.32, 1)
    p.inputs['Roughness'].default_value = 0.9
    B.hourglass_frame(walnut('hgcap', 3.0), glass('hgglass'), sand, brass('hgpost', 0.25))
    B.render('real_pickup_hourglass')


def real_pickup_bubble():
    obj(tilt=20)
    B.sphere(0.24, (0, 0, 0.27), glass('soap', film=420.0), seg=96)
    B.render('real_pickup_bubble')


def real_pickup_shell():
    obj(tilt=30)
    B.spiral_shell(glossy('shell_a', (0.62, 0.38, 0.22), rough=0.25, sss=0.2), glossy('shell_b', (0.93, 0.86, 0.76), rough=0.2, sss=0.2))
    B.render('real_pickup_shell')


def real_rock():
    obj()
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=0.27, location=(0, 0, 0.17))
    o = bpy.context.active_object
    o.scale = (1.15, 0.95, 0.68)
    tex = bpy.data.textures.new('rocknoise', 'VORONOI')
    tex.noise_scale = 0.18
    d = o.modifiers.new('disp', 'DISPLACE')
    d.texture, d.strength = tex, 0.05
    tex2 = bpy.data.textures.new('rockclouds', 'CLOUDS')
    tex2.noise_scale = 0.08
    d2 = o.modifiers.new('disp2', 'DISPLACE')
    d2.texture, d2.strength = tex2, 0.02
    granite = marble('granite', (0.38, 0.37, 0.35), (0.12, 0.12, 0.12), seed=3.0, vein_w=0.35, coat=0.0)
    next(n for n in granite.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Roughness'].default_value = 0.75
    B.smooth(o).data.materials.append(granite)
    B.render('real_rock')


def real_critter():
    obj()
    bronze = metal('bronze', BRONZE, 0.35)
    B.sphere(0.27, (0, 0.02, 0.16), bronze, scale=(1.15, 0.95, 0.6))  # a bronze tortoise ornament
    for x, y in ((-0.19, -0.14), (0.19, -0.14), (-0.19, 0.16), (0.19, 0.16)):
        B.sphere(0.06, (x, y, 0.05), bronze, scale=(1, 1, 0.7))
    B.sphere(0.1, (0, -0.27, 0.14), bronze, scale=(1, 0.9, 0.85))
    eye = glossy('cr_eye', (0.01, 0.01, 0.01), rough=0.05)
    for sx in (-1, 1):
        B.sphere(0.018, (sx * 0.045, -0.34, 0.18), eye)
    B.render('real_critter')


def real_signpost():
    obj(tilt=50)
    B.cyl(0.03, 0.38, (0, 0, 0.19), brass('spost', 0.3))
    board = B.box(0.5, 0.06, 0.2, 0.36, walnut('sboard', 2.0), bevel=0.02)
    board.location = (0, 0, 0.36)
    uv_box(board, 0.5)
    B.render('real_signpost')


OBJECTS = ('snake_ball', 'burrow', 'flag', 'star', 'key', 'lock', 'portal', 'restpad',
           'pickup_apple', 'pickup_hourglass', 'pickup_bubble', 'pickup_shell', 'rock', 'critter', 'signpost')

SPRITES = {
    'real_tray': bake_tray,
    'real_slab_cream': lambda: slab('real_slab_cream', lambda: marble('m_cream', (0.88, 0.87, 0.84), (0.3, 0.3, 0.33), coat=0.45)),
    'real_slab_fixed': lambda: slab('real_slab_fixed', lambda: marble('m_fixed', (0.66, 0.68, 0.64), (0.22, 0.24, 0.22), seed=5.0, coat=0.45)),
    'real_slab_moss': lambda: slab('real_slab_moss', lambda: marble('m_nero', (0.035, 0.035, 0.04), (0.8, 0.8, 0.77), seed=9.0, vein_w=0.04, coat=0.45)),
    **{f'real_track_{s}_{v}': (lambda s=s, v=v: bake_track(s, v == 'lit')) for s in B.TRACK_SHAPES for v in ('off', 'lit')},
    **{f'real_{o}': globals()[f'real_{o}'] for o in OBJECTS},
}


def pack():
    from PIL import Image
    names = sorted(n[:-4] for n in os.listdir(TMP) if n.endswith('.png'))
    cols = math.ceil(math.sqrt(len(names)))
    pad = 2
    cell = RES + pad * 2
    rows = math.ceil(len(names) / cols)
    atlas = Image.new('RGBA', (cols * cell, rows * cell), (0, 0, 0, 0))
    frames = {}
    for i, n in enumerate(names):
        im = Image.open(os.path.join(TMP, n + '.png')).convert('RGBA')
        x, y = (i % cols) * cell + pad, (i // cols) * cell + pad
        atlas.paste(im, (x, y))
        frames[n] = [x, y, RES, RES]
    # photo-like texture: high-quality lossy WebP (lossless would be ~5x bigger
    # for no visible gain), the alpha kept exact
    atlas.save(os.path.join(B.OUT_DIR, SHEET + '.webp'), 'WEBP', quality=92, method=6, alpha_quality=100)
    with open(os.path.join(B.OUT_DIR, SHEET + '.json'), 'w') as f:
        json.dump({'tile': RES, 'frames': frames}, f, indent=1, sort_keys=True)
    print(f'{SHEET} {atlas.size[0]}x{atlas.size[1]} with {len(names)} sprites')


if __name__ == '__main__':
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    os.makedirs(TMP, exist_ok=True)
    for name, fn in SPRITES.items():
        if not only or any(name.startswith(o) for o in only):
            fn()
    pack()
