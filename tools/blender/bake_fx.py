"""O-1: the trail party's celebration pieces (Blender, Cycles, headless).

Every tile the snake crosses throws a little party (lib/scenes/trail_party.dart):
these are its particles, rendered like the snake (E-8) in a soft, rotation-safe
studio rig and baked WHITE, so the game tints each one to the beat's colour:
  fx_star    a puffy glossy candy star
  fx_twinkle a four-point glint (emissive: it glows on any board)
  fx_gem     a faceted round-cut gem
  fx_orb     a jelly bead with a glassy coat
  fx_ribbon  a curled confetti ribbon
  fx_disc    a glossy confetti coin
  fx_ring    a polished ring (the pop ring)
  fx_drop    a jelly droplet
  fx_jelly   a rounded jelly glaze for the tile itself (squash + bounce)
256 px (the largest particle is under half a tile, sharp on QHD+ and in focus
zoom), 256 samples + OpenImageDenoise, top ~97 % white, nothing clipped.

Run (Python 3.13 venv with bpy==5.3.0 + pillow):
    /opt/blendenv/bin/python tools/blender/bake_fx.py
Writes app/assets/sprites/fx.webp + fx.json.
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bake_sprites as B  # noqa: E402
import bake_snake as S  # noqa: E402  (the rotation-safe studio rig)
import bpy  # noqa: E402

RES = 256
TMP = os.path.join(B.ROOT, 'tools', 'out', 'fx')


def studio():
    S.RES = RES
    s = S.studio()
    s.render.resolution_x = s.render.resolution_y = RES
    return s


def candy(name, rough=0.3, coat=0.8):
    m = B.mat(name, '#f6f6f6', rough=rough, coat=coat)
    p = m.node_tree.nodes['Principled BSDF']
    if 'Subsurface Weight' in p.inputs:
        p.inputs['Subsurface Weight'].default_value = 0.12
        p.inputs['Subsurface Radius'].default_value = (0.3, 0.3, 0.3)
    return m


def jelly(name):
    m = B.glass_mat(name, '#ffffff', frost=0.08, trans=0.55)
    return m


def star():
    B.star_mesh(0.4, 0.19, 0.16, candy('star'), 0.3)


def twinkle():
    glow = B.mat('glint', '#ffffff', emission='#ffffff', emit_strength=4.0)
    verts, faces = [], []
    n = 8
    for i in range(n):  # a four-point glint: long thin rays, short ones between
        a = i * math.pi / 4
        r = 0.46 if i % 2 == 0 else 0.1
        verts.append((r * math.cos(a), r * math.sin(a), 0.3))
    verts.append((0, 0, 0.36))
    c = len(verts) - 1
    for i in range(n):
        faces.append((i, (i + 1) % n, c))
    me = bpy.data.meshes.new('tw')
    me.from_pydata(verts, [], faces)
    o = B.link(bpy.data.objects.new('tw', me))
    o.data.materials.append(glow)
    B.sphere(0.08, (0, 0, 0.32), glow, seg=32)


def gem():
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.38, location=(0, 0, 0.3))
    o = bpy.context.active_object
    o.scale = (1, 1, 0.62)
    m = B.mat('gem', '#ffffff', rough=0.04, coat=1.0, emission='#ffffff', emit_strength=0.12)
    p = m.node_tree.nodes['Principled BSDF']
    if 'Transmission Weight' in p.inputs:
        p.inputs['Transmission Weight'].default_value = 0.35
    p.inputs['IOR'].default_value = 2.0
    o.data.materials.append(m)  # flat facets: no smoothing


def orb():
    B.sphere(0.36, (0, 0, 0.36), jelly('orb'), seg=96)
    B.sphere(0.2, (0, 0, 0.36), B.mat('core', '#e8e8e8', rough=0.3, emission='#ffffff', emit_strength=0.2))


def ribbon():
    """One smooth twisting strip (a curl of confetti ribbon)."""
    m = candy('ribbon', rough=0.35, coat=0.5)
    verts, faces = [], []
    n = 64
    for i in range(n + 1):
        u = i / n
        x = -0.38 + 0.76 * u
        y = 0.12 * math.sin(u * math.pi * 2.2)
        a = u * math.pi * 1.5  # the strip turns about its own length
        w = 0.085
        verts.append((x, y - w * math.cos(a), 0.3 + w * math.sin(a)))
        verts.append((x, y + w * math.cos(a), 0.3 - w * math.sin(a)))
    for i in range(n):
        faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    me = bpy.data.meshes.new('ribbon')
    me.from_pydata(verts, [], faces)
    o = B.link(bpy.data.objects.new('ribbon', me))
    sol = o.modifiers.new('thick', 'SOLIDIFY')
    sol.thickness = 0.018
    B.smooth(o, subsurf=1)
    o.data.materials.append(m)


def disc():
    o = B.cyl(0.3, 0.07, (0, 0, 0.3), candy('coin', rough=0.28, coat=0.6), bevel=0.03, verts=96)
    o.rotation_euler = (math.radians(38), math.radians(12), 0)  # a coin mid-flip, so it reads round and thick


def ring():
    B.torus(0.32, 0.06, (0, 0, 0.3), candy('ring', rough=0.15, coat=1.0))


def drop():
    o = B.teardrop(0.22, 0.32, jelly('drop'), sharp=0.9, stretch=1.7)
    o.rotation_euler = (math.radians(90), 0, 0)  # lying down, tip toward +Y (the way it flies)


def glaze():
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.1))
    o = bpy.context.active_object
    o.scale = (0.9, 0.9, 0.14)
    B.smooth(o, bevel=0.16, segments=8)
    o.data.materials.append(jelly('glaze'))


JOBS = {
    'fx_star': star, 'fx_twinkle': twinkle, 'fx_gem': gem, 'fx_orb': orb, 'fx_ribbon': ribbon,
    'fx_disc': disc, 'fx_ring': ring, 'fx_drop': drop, 'fx_jelly': glaze,
}


def main():
    B.TMP = TMP
    os.makedirs(TMP, exist_ok=True)
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    for name, fn in JOBS.items():
        if only and name not in only:
            continue
        studio()
        fn()
        B.render(name)
    pack()


def pack():
    from PIL import Image
    names = sorted(JOBS)
    cols = 3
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
    atlas.save(os.path.join(B.OUT_DIR, 'fx.webp'), 'WEBP', quality=95, method=6, alpha_quality=100)
    with open(os.path.join(B.OUT_DIR, 'fx.json'), 'w') as f:
        json.dump({'tile': RES, 'frames': frames}, f, indent=1, sort_keys=True)
    print(f'fx atlas {atlas.size[0]}x{atlas.size[1]} with {len(names)} sprites')


if __name__ == '__main__':
    main()
