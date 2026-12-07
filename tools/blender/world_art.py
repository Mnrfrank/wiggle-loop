# ===== U-1: WORLD ART — Day, Night, Black & White (Desert, Rainy in U-4) =====
# The owner (2026-12-07): the colour looks (Candy, Glass, Clay, Stone, Classic,
# Real) are gone; the game is dressed by WORLDS. Each world has its own set of
# board pieces, made of its own materials and lit by its own light:
#   day   — sunlit garden: glazed cream ceramic, oak, polished gold, red silk
#   night — moonlit: slate and basalt, silver, frosted glass, glowing moss/gems
#   mono  — black & white ink: porcelain, lacquer, chrome, graphite (no hue)
# Every piece is modelled ONCE here and rendered per world with that world's
# palette (materials) and light rig, at 256 / 360 / 512 px (WIGGLE_RES), by
# tools/blender/bake_sprites.py. Sprites are named `<world>_<piece>` so the
# game's SpriteAtlas.resolve finds them through the world's object set.
# Tubes and the snake bead are baked WHITE (the game tints them: off / lit
# track colours, skins); slabs and objects are baked in their real colours.
import math

import bpy

import bake_sprites as B

WORLDS = ('day', 'night', 'mono', 'desert', 'rain')


# ---- materials ------------------------------------------------------------------
def rich(name, color, rough=0.45, coat=0.0, metallic=0.0, emission=None, strength=0.0,
         grain=None, bump=0.0, bump_scale=60.0, sss=0.0, trans=0.0):
    """A Principled material with optional procedural detail:
    grain = (darker colour, scale, kind) mixes a noise / wave pattern into the
    base colour; bump adds a fine surface relief (glaze ripples, wood pores,
    stone pits, fabric weave)."""
    m = B.mat(name, color, rough=rough, coat=coat, metallic=metallic, emission=emission, emit_strength=strength)
    nt = m.node_tree
    p = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tc = nt.nodes.new('ShaderNodeTexCoord')
    if grain:
        dark, scale, kind = grain
        if kind == 'wave':  # wood rings / grain
            tx = nt.nodes.new('ShaderNodeTexWave')
            tx.inputs['Scale'].default_value = scale
            tx.inputs['Distortion'].default_value = 6.0
            tx.inputs['Detail'].default_value = 3.0
        else:  # mottled stone / glaze
            tx = nt.nodes.new('ShaderNodeTexNoise')
            tx.inputs['Scale'].default_value = scale
            tx.inputs['Detail'].default_value = 8.0
            tx.inputs['Roughness'].default_value = 0.6
        nt.links.new(tc.outputs['Object'], tx.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].color = B.hexcol(dark)
        ramp.color_ramp.elements[0].position = 0.35
        ramp.color_ramp.elements[1].color = B.hexcol(color)
        ramp.color_ramp.elements[1].position = 0.7
        nt.links.new(tx.outputs['Fac'], ramp.inputs['Fac'])
        nt.links.new(ramp.outputs['Color'], p.inputs['Base Color'])
    if bump:
        nz = nt.nodes.new('ShaderNodeTexNoise')
        nz.inputs['Scale'].default_value = bump_scale
        nz.inputs['Detail'].default_value = 10.0
        nt.links.new(tc.outputs['Object'], nz.inputs['Vector'])
        bp = nt.nodes.new('ShaderNodeBump')
        bp.inputs['Strength'].default_value = bump
        bp.inputs['Distance'].default_value = 0.02
        nt.links.new(nz.outputs['Fac'], bp.inputs['Height'])
        nt.links.new(bp.outputs['Normal'], p.inputs['Normal'])
    if sss and 'Subsurface Weight' in p.inputs:
        p.inputs['Subsurface Weight'].default_value = sss
    if trans and 'Transmission Weight' in p.inputs:
        p.inputs['Transmission Weight'].default_value = trans
        p.inputs['IOR'].default_value = 1.45
    return m


def palette(w):
    """Every material a world's pieces are made of."""
    if w == 'day':
        return {
            'wood': rich('wood', '#c08a55', rough=0.55, coat=0.2, grain=('#9a6a40', 22.0, 'noise'), bump=0.12, bump_scale=140),
            'wood2': rich('wood2', '#7d5134', rough=0.6, grain=('#5a3720', 26.0, 'noise'), bump=0.15, bump_scale=140),
            'gold': rich('gold', '#f2c14e', rough=0.22, coat=0.6, metallic=0.95),
            'steel': rich('steel', '#d5dbe6', rough=0.25, metallic=0.9),
            'cloth': rich('cloth', '#ff4f5e', rough=0.75, sss=0.1, bump=0.25, bump_scale=220),
            'cloth2': rich('cloth2', '#ffd9a0', rough=0.8, bump=0.2, bump_scale=220),
            'accent': rich('accent', '#3fb6ff', rough=0.15, coat=1.0),
            'gem': rich('gem', '#5fd0ff', rough=0.05, coat=1.0, trans=0.6, emission='#9fe6ff', strength=0.2),
            'stone': rich('stone', '#c8beb0', rough=0.85, grain=('#9b9080', 14.0, 'noise'), bump=0.35, bump_scale=40),
            'stone2': rich('stone2', '#a39a8c', rough=0.9, grain=('#7d7466', 18.0, 'noise'), bump=0.4, bump_scale=40),
            'grass': rich('grass', '#79c257', rough=0.8, grain=('#4f9a3a', 25.0, 'noise'), bump=0.3, bump_scale=120),
            'soil': rich('soil', '#4a3222', rough=1.0, bump=0.3),
            'glass': rich('glass', '#ffffff', rough=0.04, coat=1.0, trans=0.9),
            'sand': rich('sand', '#f0c46c', rough=0.9, bump=0.3, bump_scale=200),
            'apple': rich('apple', '#e8343f', rough=0.25, coat=0.8, grain=('#b81f2d', 6.0, 'noise')),
            'leaf': rich('leaf', '#4caf50', rough=0.5, coat=0.3),
            'shell_a': rich('shell_a', '#ffb38a', rough=0.25, coat=1.0),
            'shell_b': rich('shell_b', '#fff1e3', rough=0.25, coat=1.0),
            'bug': rich('bug', '#e5262f', rough=0.18, coat=1.0),
            'ink': rich('ink', '#1d2333', rough=0.2, coat=1.0),
            'white': rich('white', '#ffffff', rough=0.3, coat=0.6),
            'glow': None,
        }
    if w == 'night':
        moon = '#8ff7e4'
        return {
            'wood': rich('wood', '#4a3d5e', rough=0.55, coat=0.3, grain=('#372d4a', 22.0, 'noise'), bump=0.12, bump_scale=140),
            'wood2': rich('wood2', '#2f2742', rough=0.6, grain=('#1e1830', 26.0, 'noise'), bump=0.15, bump_scale=140),
            'gold': rich('gold', '#e9eefc', rough=0.18, coat=0.8, metallic=0.95),  # silver under the moon
            'steel': rich('steel', '#aab3d2', rough=0.25, metallic=0.9),
            'cloth': rich('cloth', '#7b6cff', rough=0.7, sss=0.15, bump=0.25, bump_scale=220, emission='#7b6cff', strength=0.35),
            'cloth2': rich('cloth2', '#c7c2ff', rough=0.8, bump=0.2, bump_scale=220, emission='#9a90ff', strength=0.2),
            'accent': rich('accent', moon, rough=0.15, coat=1.0, emission=moon, strength=1.4),
            'gem': rich('gem', moon, rough=0.05, coat=1.0, trans=0.5, emission=moon, strength=2.0),
            'stone': rich('stone', '#4a5272', rough=0.75, grain=('#2c3250', 14.0, 'noise'), bump=0.35, bump_scale=40),
            'stone2': rich('stone2', '#323a58', rough=0.85, grain=('#1f2540', 18.0, 'noise'), bump=0.4, bump_scale=40),
            'grass': rich('grass', '#2e6b62', rough=0.8, grain=('#1d4a44', 25.0, 'noise'), bump=0.3, bump_scale=120,
                          emission='#2fd9b8', strength=0.25),
            'soil': rich('soil', '#141826', rough=1.0, bump=0.3),
            'glass': rich('glass', '#dfe8ff', rough=0.06, coat=1.0, trans=0.85, emission='#bfe0ff', strength=0.15),
            'sand': rich('sand', moon, rough=0.6, emission=moon, strength=1.2),
            'apple': rich('apple', '#ff4f7a', rough=0.25, coat=0.9, emission='#ff4f7a', strength=0.25),
            'leaf': rich('leaf', '#3fd6a8', rough=0.4, coat=0.4, emission='#3fd6a8', strength=0.4),
            'shell_a': rich('shell_a', '#b8a8ff', rough=0.2, coat=1.0, emission='#9a88ff', strength=0.3),
            'shell_b': rich('shell_b', '#eef0ff', rough=0.2, coat=1.0),
            'bug': rich('bug', '#2a2f4a', rough=0.15, coat=1.0),
            'ink': rich('ink', '#0e1224', rough=0.2, coat=1.0),
            'white': rich('white', '#f2f6ff', rough=0.3, coat=0.6),
            'glow': rich('glow', '#fff4a8', rough=0.3, emission='#fff1a0', strength=4.0),  # fireflies, lantern
        }
    if w == 'desert':
        # sun-baked: sandstone, terracotta, bleached wood, turquoise, brass
        return {
            'wood': rich('wood', '#d8b98c', rough=0.75, grain=('#b8956a', 22.0, 'noise'), bump=0.2, bump_scale=140),
            'wood2': rich('wood2', '#a7774b', rough=0.7, grain=('#7d5530', 26.0, 'noise'), bump=0.2, bump_scale=140),
            'gold': rich('gold', '#e9b04a', rough=0.3, coat=0.4, metallic=0.95),
            'steel': rich('steel', '#c9a46a', rough=0.35, metallic=0.85),  # brass
            'cloth': rich('cloth', '#e2552d', rough=0.8, bump=0.3, bump_scale=220, grain=('#b83a1d', 30.0, 'noise')),
            'cloth2': rich('cloth2', '#f3d9a6', rough=0.85, bump=0.3, bump_scale=260, grain=('#e0b878', 40.0, 'wave')),
            'accent': rich('accent', '#1fb5a8', rough=0.25, coat=0.6),
            'gem': rich('gem', '#2ad4c4', rough=0.05, coat=1.0, trans=0.5, emission='#7ff0e4', strength=0.3),
            'stone': rich('stone', '#e2c08f', rough=0.9, grain=('#c49b63', 16.0, 'noise'), bump=0.4, bump_scale=50),
            'stone2': rich('stone2', '#c46a3f', rough=0.88, grain=('#9a4b28', 12.0, 'wave'), bump=0.45, bump_scale=40),
            'grass': rich('grass', '#b8a24e', rough=0.9, grain=('#8c7a33', 25.0, 'noise'), bump=0.3, bump_scale=120),
            'soil': rich('soil', '#5a3820', rough=1.0, bump=0.3),
            'glass': rich('glass', '#fff4e0', rough=0.05, coat=1.0, trans=0.9),
            'sand': rich('sand', '#f0c46c', rough=0.9, bump=0.3, bump_scale=200),
            'apple': rich('apple', '#f28c28', rough=0.3, coat=0.7, grain=('#d0661a', 6.0, 'noise')),  # a desert orange
            'leaf': rich('leaf', '#6e9a3a', rough=0.5, coat=0.3),
            'shell_a': rich('shell_a', '#e0a46a', rough=0.3, coat=1.0),
            'shell_b': rich('shell_b', '#fff3e0', rough=0.3, coat=1.0),
            'bug': rich('bug', '#2f8a6a', rough=0.15, coat=1.0, metallic=0.8),  # a scarab
            'ink': rich('ink', '#2a1d14', rough=0.2, coat=1.0),
            'white': rich('white', '#fff8ec', rough=0.3, coat=0.6),
            'glow': None,
        }
    if w == 'rain':
        # wet: dark slate, glossy moss, a yellow raincoat, puddle blues
        return {
            'wood': rich('wood', '#6a5848', rough=0.25, coat=0.9, grain=('#4a3c30', 22.0, 'noise'), bump=0.12, bump_scale=140),
            'wood2': rich('wood2', '#43372d', rough=0.25, coat=0.9, grain=('#2e251e', 26.0, 'noise'), bump=0.12, bump_scale=140),
            'gold': rich('gold', '#f2c94c', rough=0.18, coat=1.0, metallic=0.9),
            'steel': rich('steel', '#b9c6d2', rough=0.15, coat=0.8, metallic=0.9),
            'cloth': rich('cloth', '#ffcc22', rough=0.25, coat=0.9),  # raincoat yellow
            'cloth2': rich('cloth2', '#5aa05a', rough=0.3, coat=0.8, grain=('#3c7a3c', 8.0, 'noise')),  # a lily pad
            'accent': rich('accent', '#5ab4e6', rough=0.1, coat=1.0),
            'gem': rich('gem', '#8fd3ff', rough=0.03, coat=1.0, trans=0.7),
            'stone': rich('stone', '#7d8a94', rough=0.2, coat=0.9, grain=('#5d6a74', 14.0, 'noise'), bump=0.3, bump_scale=40),
            'stone2': rich('stone2', '#4f5b64', rough=0.18, coat=1.0, grain=('#36414a', 18.0, 'noise'), bump=0.35, bump_scale=40),
            'grass': rich('grass', '#4f8f4a', rough=0.3, coat=0.8, grain=('#386c35', 25.0, 'noise'), bump=0.25, bump_scale=120),
            'soil': rich('soil', '#1e1a16', rough=0.4, coat=0.6, bump=0.3),
            'glass': rich('glass', '#e8f4ff', rough=0.03, coat=1.0, trans=0.9),
            'sand': rich('sand', '#7cc4f0', rough=0.1, coat=1.0),  # the hourglass runs with rain
            'apple': rich('apple', '#d93a4a', rough=0.12, coat=1.0, grain=('#a8202e', 6.0, 'noise')),
            'leaf': rich('leaf', '#4caf50', rough=0.2, coat=0.9),
            'shell_a': rich('shell_a', '#a88a6a', rough=0.15, coat=1.0),  # a snail shell
            'shell_b': rich('shell_b', '#efe6da', rough=0.15, coat=1.0),
            'bug': rich('bug', '#3a6fb0', rough=0.1, coat=1.0),
            'ink': rich('ink', '#121820', rough=0.15, coat=1.0),
            'white': rich('white', '#f4f8fc', rough=0.2, coat=0.8),
            'glow': None,
        }
    # mono: pure greys — porcelain, black lacquer, chrome, graphite
    return {
        'wood': rich('wood', '#9a9a9a', rough=0.5, coat=0.4, grain=('#7a7a7a', 22.0, 'noise'), bump=0.1, bump_scale=140),
        'wood2': rich('wood2', '#3c3c3c', rough=0.45, coat=0.6, grain=('#262626', 26.0, 'noise'), bump=0.1, bump_scale=140),
        'gold': rich('gold', '#f4f4f4', rough=0.12, coat=1.0, metallic=1.0),  # chrome
        'steel': rich('steel', '#bdbdbd', rough=0.2, metallic=1.0),
        'cloth': rich('cloth', '#151515', rough=0.6, coat=0.3, bump=0.2, bump_scale=220),
        'cloth2': rich('cloth2', '#efefef', rough=0.7, bump=0.2, bump_scale=220),
        'accent': rich('accent', '#111111', rough=0.12, coat=1.0),
        'gem': rich('gem', '#ffffff', rough=0.03, coat=1.0, trans=0.8),
        'stone': rich('stone', '#d6d6d6', rough=0.6, grain=('#a8a8a8', 14.0, 'noise'), bump=0.3, bump_scale=40),
        'stone2': rich('stone2', '#5a5a5a', rough=0.7, grain=('#3a3a3a', 18.0, 'noise'), bump=0.35, bump_scale=40),
        'grass': rich('grass', '#7a7a7a', rough=0.8, grain=('#4a4a4a', 25.0, 'noise'), bump=0.3, bump_scale=120),
        'soil': rich('soil', '#0c0c0c', rough=1.0, bump=0.3),
        'glass': rich('glass', '#ffffff', rough=0.04, coat=1.0, trans=0.9),
        'sand': rich('sand', '#2a2a2a', rough=0.9, bump=0.3, bump_scale=200),
        'apple': rich('apple', '#1b1b1b', rough=0.2, coat=1.0),
        'leaf': rich('leaf', '#eeeeee', rough=0.4, coat=0.4),
        'shell_a': rich('shell_a', '#2b2b2b', rough=0.2, coat=1.0),
        'shell_b': rich('shell_b', '#f5f5f5', rough=0.2, coat=1.0),
        'bug': rich('bug', '#121212', rough=0.15, coat=1.0),
        'ink': rich('ink', '#0a0a0a', rough=0.2, coat=1.0),
        'white': rich('white', '#ffffff', rough=0.3, coat=0.6),
        'glow': None,
    }


# ---- light rigs -------------------------------------------------------------------
def stage(w, tilt=22.0, sun_tilt=30.0, scale=1.0):
    """The world's light: day = warm high sun + blue sky fill; night = cool moon
    key, low ambient (glowing parts carry it); mono = neutral studio softbox.
    Every rig keeps the white top of a piece just under clipping."""
    if w == 'day':
        s = B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt, sun_strength=2.3, ambient=0.5, world_col='#eaf4ff')
        tint = (1.0, 0.96, 0.88)
    elif w == 'night':
        s = B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt, sun_strength=1.6, ambient=0.32, world_col='#b9c8ff')
        tint = (0.82, 0.9, 1.0)
    elif w == 'desert':
        s = B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt + 8, sun_strength=2.6, ambient=0.45, world_col='#ffe9c8')
        tint = (1.0, 0.9, 0.74)  # a low, hot sun
    elif w == 'rain':
        s = B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt * 0.5, sun_strength=1.2, ambient=0.75, world_col='#cfdbe6')
        tint = (0.86, 0.92, 1.0)  # overcast: soft light, glossy wet highlights
    else:
        s = B.reset(tilt_deg=tilt, sun_tilt_deg=sun_tilt, sun_strength=2.1, ambient=0.5, world_col='#ffffff')
        tint = (1.0, 1.0, 1.0)
    sun = bpy.data.objects['sun']
    sun.data.color = tint
    sun.data.angle = math.radians(12)  # crisper, studio-like shadows
    s.cycles.samples = 128 if B.RES >= 448 else 96
    if scale != 1.0:
        s.camera.data.ortho_scale = scale
    # a soft rim from behind so every piece separates from the board
    rim = bpy.data.objects.new('rim', bpy.data.lights.new('rim', 'AREA'))
    rim.data.energy = 60 if w != 'night' else 90
    rim.data.size = 2.0
    rim.data.color = {'day': (1.0, 0.95, 0.9), 'night': (0.7, 0.85, 1.0), 'desert': (1.0, 0.85, 0.65), 'rain': (0.8, 0.9, 1.0)}.get(w, (1, 1, 1))
    rim.location = (0.0, 2.2, 1.6)
    rim.rotation_euler = (math.radians(-55), 0, 0)
    s.collection.objects.link(rim)
    B.shadow_catcher(0)
    return s


# ---- pieces ----------------------------------------------------------------------
def lumpy(o, amount=0.08, seed=1.0):
    """Deterministic lumps (no RNG: bakes are identical on every machine)."""
    for i, v in enumerate(o.data.vertices):
        k = 1 + amount * math.sin((i + seed) * 12.9898) * math.cos((i + seed) * 78.233)
        v.co = v.co * k
    return o


def blades(P, cx, cy, r, n, h=0.07, seed=0):
    """A ring of little grass blades / tufts around a point."""
    for i in range(n):
        a = i * 2 * math.pi / n + math.sin(i * 7.1 + seed) * 0.3
        rr = r * (0.85 + 0.15 * math.sin(i * 3.3 + seed))
        bpy.ops.mesh.primitive_cone_add(radius1=0.018, radius2=0.0, depth=h * (0.8 + 0.4 * abs(math.sin(i * 1.7))),
                                        location=(cx + rr * math.cos(a), cy + rr * math.sin(a), h * 0.45), vertices=8)
        b = bpy.context.active_object
        b.rotation_euler = (math.sin(i) * 0.35, math.cos(i * 1.3) * 0.35, 0)
        B.smooth(b).data.materials.append(P['grass'])


def snake_ball(w, P):
    # white, tinted per skin: a glossy bead with a faint scale relief
    stage(w, tilt=0, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    bead = rich('bead', '#ffffff', rough=0.32 if w != 'mono' else 0.25, coat=0.9, bump=0.08, bump_scale=90)
    B.sphere(0.42, (0, 0, 0.42), bead, seg=64)
    return 'snake_ball'


def burrow(w, P):
    stage(w, tilt=26, sun_tilt=24)
    P = palette(w)  # made after the reset (it wipes materials)
    mound = B.sphere(0.36, (0, 0.02, 0.0), P['grass'], scale=(1.15, 1.0, 0.38), seg=64)
    lumpy(mound, 0.03, 3)
    B.torus(0.24, 0.07, (0, 0, 0.15), P['wood'], scale=(1.12, 0.95, 0.7))
    B.cyl(0.22, 0.03, (0, 0, 0.15), P['soil'], scale=(1.12, 0.95, 1))  # the dark way in, above the mound
    blades(P, 0, 0.02, 0.36, 14, seed=1)
    if P['glow']:  # night: two glowing mushrooms beside the den
        for (x, y, s) in ((0.32, -0.22, 1.6), (0.4, -0.06, 1.1), (-0.36, -0.18, 1.2)):
            B.cyl(0.012 * s, 0.07 * s, (x, y, 0.035 * s), P['white'])
            B.sphere(0.035 * s, (x, y, 0.075 * s), P['accent'], scale=(1, 1, 0.55))
    return 'burrow'


def flag(w, P):
    stage(w, tilt=40, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.cyl(0.13, 0.05, (0, 0, 0.025), P['stone'], bevel=0.02)
    B.cyl(0.022, 0.64, (0, 0, 0.34), P['wood2'], bevel=0.006, verts=24)
    B.sphere(0.045, (0, 0, 0.68), P['gold'])
    # a silk pennant with a gentle wave (subdivided + displaced)
    me = bpy.data.meshes.new('cloth')
    verts, faces = [], []
    nx, nz = 10, 6
    for i in range(nx + 1):
        for j in range(nz + 1):
            u, v = i / nx, j / nz
            half = 0.15 * (1 - u)  # tapers to the tip
            z = 0.5 + (v - 0.5) * 2 * half
            x = 0.02 + u * 0.4
            y = 0.03 * math.sin(u * math.pi * 1.6)
            verts.append((x, y, z))
    for i in range(nx):
        for j in range(nz):
            a = i * (nz + 1) + j
            faces.append((a, a + nz + 1, a + nz + 2, a + 1))
    me.from_pydata(verts, [], faces)
    cl = B.link(bpy.data.objects.new('cloth', me))
    cl.modifiers.new('solid', 'SOLIDIFY').thickness = 0.012
    B.smooth(cl, subsurf=1).data.materials.append(P['cloth'])
    return 'flag'


def star(w, P):
    stage(w, tilt=18, sun_tilt=28)
    P = palette(w)  # made after the reset (it wipes materials)
    B.star_mesh(0.34, 0.16, 0.13, P['gold'], 0.13)
    if w == 'night':  # a halo ring of light under it
        B.torus(0.3, 0.012, (0, 0, 0.02), P['accent'])
    return 'star'


def key(w, P):
    stage(w, tilt=15, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.key_shape(P['gold'], chunk=1.1)
    B.sphere(0.04, (-0.14, 0, 0.09), P['gem'])
    return 'key'


def lock(w, P):
    stage(w, tilt=45, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.box(0.4, 0.16, 0.32, 0.16, P['gold'], bevel=0.06)
    sh = B.torus(0.12, 0.04, (0, 0, 0.34), P['steel'], rot=(math.radians(90), 0, 0))
    B.cyl(0.035, 0.02, (0, -0.085, 0.18), P['ink'], scale=(1, 1, 1)).rotation_euler = (math.radians(90), 0, 0)
    return 'lock'


def portal(w, P):
    stage(w, tilt=12, sun_tilt=12)
    P = palette(w)  # made after the reset (it wipes materials)
    B.torus(0.33, 0.06, (0, 0, 0.04), P['stone'], scale=(1, 1, 0.8))
    for i in range(6):  # gem inlays round the ring
        a = i * math.pi / 3
        B.sphere(0.035, (0.33 * math.cos(a), 0.33 * math.sin(a), 0.085), P['gem'])
    sc = {'day': ('#7a5cff', '#a58bff', '#2a1c66'), 'night': ('#8ff7e4', '#8ff7e4', '#2a1c66'), 'desert': ('#1fb5a8', '#7ff0e4', '#0c5a52'),
          'rain': ('#3a7fc0', '#8fd3ff', '#163a5c'), 'mono': ('#111111', None, '#ffffff')}[w]
    swirl = rich('swirl', sc[0], rough=0.2, coat=1.0, emission=sc[1], strength=0.0 if sc[1] is None else 0.9,
                 grain=(sc[2], 7.0, 'wave'))
    B.cyl(0.28, 0.02, (0, 0, 0.03), swirl)
    return 'portal'


def restpad(w, P):
    stage(w, tilt=20, sun_tilt=18)
    P = palette(w)  # made after the reset (it wipes materials)
    c = B.sphere(0.34, (0, 0, 0.06), P['cloth2'], scale=(1, 1, 0.22), seg=64)
    B.torus(0.32, 0.035, (0, 0, 0.06), P['cloth'], scale=(1, 1, 0.6))
    for i in range(4):  # tufted buttons
        a = i * math.pi / 2 + math.pi / 4
        B.sphere(0.022, (0.14 * math.cos(a), 0.14 * math.sin(a), 0.135), P['cloth'], scale=(1, 1, 0.6))
    B.sphere(0.026, (0, 0, 0.14), P['cloth'], scale=(1, 1, 0.6))
    return 'restpad'


def apple(w, P):
    stage(w, tilt=24, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    a = B.sphere(0.26, (0, 0, 0.26), P['apple'], scale=(1.05, 1.05, 0.95), seg=64)
    B.sphere(0.06, (0, 0, 0.5), P['soil'], scale=(1, 1, 0.4))
    B.cyl(0.016, 0.12, (0, 0, 0.55), P['wood2'], verts=12)
    lf = B.sphere(0.07, (0.07, 0, 0.58), P['leaf'], scale=(1.4, 0.55, 0.18))
    lf.rotation_euler = (0, math.radians(-25), math.radians(20))
    return 'pickup_apple'


def hourglass(w, P):
    stage(w, tilt=20, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.hourglass_frame(P['wood'], P['glass'], P['sand'], P['wood2'])
    return 'pickup_hourglass'


def bubble(w, P):
    stage(w, tilt=20, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    film = rich('film', '#cdefff' if w != 'mono' else '#ffffff', rough=0.02, coat=1.0, trans=0.95,
                emission='#c9b6ff' if w == 'day' else '#8ff7e4' if w == 'night' else None,
                strength=0.25 if w != 'mono' else 0.0)
    B.sphere(0.25, (0, 0, 0.27), film, seg=64)
    hl = rich('hl', '#ffffff', emission='#ffffff', strength=1.5)
    B.sphere(0.05, (-0.09, -0.16, 0.39), hl, scale=(1.5, 0.6, 0.8))
    B.sphere(0.022, (0.1, -0.18, 0.18), hl)
    return 'pickup_bubble'


def shell(w, P):
    stage(w, tilt=30, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.spiral_shell(P['shell_a'], P['shell_b'], chunky=True)
    return 'pickup_shell'


def rock(w, P):
    stage(w, tilt=22, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.3, location=(0, 0.02, 0.14))
    o = bpy.context.active_object
    o.scale = (1.2, 0.95, 0.75)
    lumpy(o, 0.16, 5)
    bv = o.modifiers.new('bevel', 'BEVEL')
    bv.width = 0.02
    bv.segments = 3
    o.data.materials.append(P['stone2'])  # flat facets: a chiselled boulder
    pebble = B.sphere(0.09, (0.25, -0.18, 0.05), P['stone'], scale=(1.2, 1, 0.6), seg=32)
    lumpy(pebble, 0.06, 9)
    moss = B.sphere(0.12, (-0.12, 0.06, 0.31), P['grass'], scale=(1.4, 1.0, 0.3), seg=32)
    lumpy(moss, 0.1, 2)
    if P['glow']:  # night: fireflies resting on the stone
        for (x, y, z) in ((0.05, -0.1, 0.36), (-0.2, -0.05, 0.28), (0.2, 0.1, 0.3)):
            B.sphere(0.018, (x, y, z), P['glow'])
    return 'rock'


def critter(w, P):
    stage(w, tilt=26, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    # a round beetle: shell halves, head, spots, eyes (day ladybug, night
    # firefly with a glowing tail, mono ink beetle)
    B.sphere(0.22, (0, 0.03, 0.1), P['bug'], scale=(1.0, 1.12, 0.78), seg=64)
    B.box(0.012, 0.42, 0.02, 0.27, P['ink'], bevel=0.004).location = (0, 0.04, 0.265)  # wing seam
    B.sphere(0.1, (0, -0.2, 0.1), P['ink'], scale=(1.1, 0.8, 0.9))
    spot = P['ink'] if w != 'mono' else P['white']
    for (x, y) in ((-0.1, 0.05), (0.1, 0.05), (-0.08, 0.16), (0.09, 0.15), (0.0, -0.05)):
        B.sphere(0.028, (x * 1.3, y, 0.24 - abs(x) * 0.35), spot, scale=(1, 1, 0.35))
    if P['glow']:
        B.sphere(0.08, (0, 0.22, 0.1), P['glow'], scale=(1, 0.8, 0.8))
    B.eyes(0, -0.27, 0.17, 0.045, r=0.03)
    return 'critter'


def signpost(w, P):
    stage(w, tilt=40, sun_tilt=30)
    P = palette(w)  # made after the reset (it wipes materials)
    B.cyl(0.12, 0.04, (0, 0, 0.02), P['stone'], bevel=0.015)
    B.box(0.05, 0.05, 0.5, 0.25, P['wood2'], bevel=0.012)
    B.box(0.42, 0.05, 0.16, 0.42, P['wood'], bevel=0.02).location = (0, -0.03, 0.42)
    return 'signpost'


def slab(w, P, kind):
    """The tile itself. Day: glazed cream ceramic; Night: polished slate;
    Mono: white porcelain. Fixed tiles are a step darker; the rock slab is the
    world's ground (moss, dark basalt, graphite)."""
    B.reset(sun_tilt_deg=14, sun_strength=1.9 if w != 'night' else 1.7, ambient=0.42,
            world_col={'day': '#fff8ee', 'night': '#c9d4ff', 'desert': '#ffe9c8', 'rain': '#dde7f0'}.get(w, '#ffffff'))
    bpy.context.scene.cycles.samples = 128 if B.RES >= 448 else 96
    B.shadow_catcher(0)
    cols = {
        'day': {'tile': ('#fbf3e4', '#eadcc2'), 'fixed': ('#e4eedb', '#c9d9bb'), 'rock': ('#9cc47e', '#6f9c56')},
        'night': {'tile': ('#3a4670', '#2b355a'), 'fixed': ('#2a3456', '#1e2744'), 'rock': ('#1f2a3e', '#141b2c')},
        'mono': {'tile': ('#f7f7f5', '#e2e2e0'), 'fixed': ('#d4d4d2', '#bcbcba'), 'rock': ('#3a3a3a', '#262626')},
        'desert': {'tile': ('#f2dcb4', '#e2c28e'), 'fixed': ('#d9845a', '#b8653e'), 'rock': ('#e6c27e', '#c99f58')},
        'rain': {'tile': ('#9fb0bc', '#7f909c'), 'fixed': ('#7d9583', '#5f7765'), 'rock': ('#3f4a52', '#2c353c')},
    }[w][kind]
    wet = w == 'rain'
    m = rich(f'slab_{kind}', cols[0], rough=0.12 if wet else 0.6 if w == 'desert' else 0.32 if w != 'night' else 0.28,
             coat=1.0 if wet else 0.15 if w == 'desert' else 0.7 if kind != 'rock' else 0.2,
             grain=(cols[1], 3.0 if kind != 'rock' else 18.0, 'noise'), bump=0.015 if kind != 'rock' else 0.3,
             bump_scale=40 if kind != 'rock' else 30)
    B.box(0.9, 0.9, 0.15, 0.075, m, bevel=0.12)
    return {'tile': 'slab', 'fixed': 'slab_fixed', 'rock': 'slab_rock'}[kind]


def tube(w, shape):
    """White pipes the game tints (off / lit): day = glazed ceramic, night =
    frosted satin, mono = lacquered porcelain."""
    B.reset(sun_tilt_deg=0, sun_strength=1.4, ambient=0.4, world_col='#ffffff')
    bpy.context.scene.cycles.samples = 96
    B.shadow_catcher(0)
    m = {
        'day': rich('t', '#ffffff', rough=0.2, coat=1.0, bump=0.03, bump_scale=80),
        'night': rich('t', '#ffffff', rough=0.5, coat=0.3, bump=0.05, bump_scale=120),
        'mono': rich('t', '#ffffff', rough=0.12, coat=1.0),
        'desert': rich('t', '#ffffff', rough=0.7, coat=0.1, bump=0.08, bump_scale=160),  # sun-baked terracotta
        'rain': rich('t', '#ffffff', rough=0.06, coat=1.0, bump=0.04, bump_scale=60),  # wet glaze, beaded
    }[w]
    for pts in B.TRACK_SHAPES[shape]:
        o = B.tube(pts, 0.135, m, z=0.12)
        o.scale = (1, 1, 0.8)
    return f'tube_{shape}'


OBJECTS = (snake_ball, burrow, flag, star, key, lock, portal, restpad, apple, hourglass, bubble, shell, rock, critter,
           signpost)


def sprites():
    """name -> bake function, for bake_sprites.SPRITES."""
    out = {}
    for w in WORLDS:
        for fn in OBJECTS:
            def go(fn=fn, w=w):
                name = fn(w, None)
                B.render(f'{w}_{name}')
            out[f'{w}_{fn.__name__ if fn.__name__ not in ("apple", "hourglass", "bubble", "shell") else "pickup_" + fn.__name__}'] = go
        for kind in ('tile', 'fixed', 'rock'):
            def gs(kind=kind, w=w):
                name = slab(w, None, kind)
                B.render(f'{w}_{name}')
            out[f'{w}_{"slab" if kind == "tile" else "slab_" + kind}'] = gs
        for shape in B.TRACK_SHAPES:
            def gt(shape=shape, w=w):
                B.render(f'{w}_{tube(w, shape)}')
            out[f'{w}_tube_{shape}'] = gt
    return out
