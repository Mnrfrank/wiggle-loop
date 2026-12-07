"""E-8: UHD studio bake of the snake (Blender, Cycles, headless).

The snake used to be one tinted ball with eyes painted by code. This bakes a
proper set at 512 px (UHD: sharp on 4K tablets and in focus-mode zoom):
  (U-1: every part is baked per world: day_snake_head, night_snake_body, …)
  snake_head        — a sculpted head (one smooth teardrop: domed skull
                      narrowing to a soft snout, brow ridges, nostrils), facing +X
  snake_body        — a body bead with fine raised scales
  snake_eyes        — glossy eyes with pupils and catch-lights, drawn UNTINTED
                      on top of the head, so every skin keeps real eyes
  snake_eyes_scared — the same with small pupils (trapped / bumping)
  <world>_snake_head / <world>_snake_body for day, night and mono (glossy
  candy-smooth skin, frosted pearl with a glowing core, glazed porcelain).

Studio lighting, kept ROTATION-SAFE because the head and beads turn with the
snake: a large overhead softbox (key), a ring of four soft fills at 40 degrees
and a rim ring low around the subject, so the shading reads the same from
every direction. 256 samples + OpenImageDenoise, Standard view transform, and
the heads/beads are pure white (top ~97 %) so the skin colour tints them
exactly. Framing matches the old ball (radius 0.42 of the frame), so the game
draws them at the same sizes.

Run (Python 3.13 venv with bpy==5.3.0 + pillow):
    /opt/blendenv/bin/python tools/blender/bake_snake.py
Writes app/assets/sprites/snake.png + snake.json.
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bake_sprites as B  # noqa: E402  (shared helpers: materials, spheres, render)
import bpy  # noqa: E402

RES = 512
TMP = os.path.join(B.ROOT, 'tools', 'out', 'snake')
B.TMP = TMP  # B.render writes here


def studio():
    """Blank scene with the rotation-safe studio rig."""
    B.reset(sun_strength=0.0, ambient=0.18, world_col='#ffffff')
    s = bpy.context.scene
    s.render.resolution_x = s.render.resolution_y = RES
    s.cycles.samples = 256
    s.cycles.use_denoising = True
    try:
        s.cycles.denoiser = 'OPENIMAGEDENOISE'
    except TypeError:
        pass
    s.cycles.max_bounces = 12
    s.cycles.transmission_bounces = 12
    for o in list(s.objects):  # the helper's sun: replaced by the rig
        if o.type == 'LIGHT':
            bpy.data.objects.remove(o)

    def area(name, loc, size, energy, aim=(0, 0, 0.3)):
        light = bpy.data.lights.new(name, 'AREA')
        light.shape = 'DISK'
        light.size = size
        light.energy = energy
        o = bpy.data.objects.new(name, light)
        o.location = loc
        s.collection.objects.link(o)
        d = (aim[0] - loc[0], aim[1] - loc[1], aim[2] - loc[2])
        o.rotation_euler = _look(d)
        return o

    area('key', (0, 0, 6), 5.0, 230)  # overhead softbox
    for i in range(4):  # fill ring
        a = math.pi / 4 + i * math.pi / 2
        area(f'fill{i}', (4 * math.cos(a), 4 * math.sin(a), 3.4), 2.5, 32)
    for i in range(6):  # low rim ring: a bright edge all round
        a = i * math.pi / 3
        area(f'rim{i}', (3.2 * math.cos(a), 3.2 * math.sin(a), 0.6), 1.2, 9, aim=(0, 0, 0.35))
    return s


def _look(d):
    """Euler rotation pointing a light's -Z along direction d."""
    x, y, z = d
    pitch = math.atan2(math.hypot(x, y), -z)
    yaw = math.atan2(y, x) + math.pi / 2
    return (pitch, 0, yaw)


# ---- materials -----------------------------------------------------------------
def candy_skin(name='skin'):
    """Glossy white candy skin with a whisper of subsurface (tinted in game)."""
    m = B.mat(name, '#ffffff', rough=0.34, coat=0.45)  # a soft sheen, never a burnt-out highlight
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = B.hexcol('#f4f4f4')
    p = m.node_tree.nodes['Principled BSDF']
    if 'Subsurface Weight' in p.inputs:
        p.inputs['Subsurface Weight'].default_value = 0.15
        p.inputs['Subsurface Radius'].default_value = (0.3, 0.3, 0.3)
    return m


def add_scales(m, scale=22.0, strength=0.3):
    """Fine raised scales: a Voronoi cell pattern into the normal (bump)."""
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    vor = nt.nodes.new('ShaderNodeTexVoronoi')
    vor.inputs['Scale'].default_value = scale
    try:
        vor.feature = 'SMOOTH_F1'
    except TypeError:
        pass
    bump = nt.nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = strength
    bump.inputs['Distance'].default_value = 0.02
    nt.links.new(vor.outputs['Distance'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], p.inputs['Normal'])
    return m


def look_material(look, part):
    """U-1: the snake of each world, baked WHITE (skins tint it):
    day = glossy candy-smooth skin with fine scales, night = frosted pearl with
    a soft inner glow, mono = glazed porcelain with very fine scales."""
    if look in ('day', 'desert'):
        m = candy_skin(f'{part}_{look}')
    elif look == 'rain':
        m = B.mat(f'{part}_rain', '#e4e4e4', rough=0.16, coat=0.8)  # wet and glossy (never clipped: skins must tint it)
    elif look == 'night':
        m = B.mat(f'{part}_night', '#ffffff', rough=0.16, coat=1.0)
        pr = m.node_tree.nodes['Principled BSDF']
        if 'Transmission Weight' in pr.inputs:
            pr.inputs['Transmission Weight'].default_value = 0.6  # frosted: reads bright when tinted
        pr.inputs['IOR'].default_value = 1.45
    else:
        m = B.mat(f'{part}_mono', '#f2f2f2', rough=0.3, coat=1.0)
        pr = m.node_tree.nodes['Principled BSDF']
        pr.inputs['Coat Roughness'].default_value = 0.03
        pr.inputs['Subsurface Weight'].default_value = 0.2
        pr.inputs['Subsurface Radius'].default_value = (0.25, 0.25, 0.25)
    if part == 'body':
        add_scales(m, scale=30.0 if look == 'mono' else 22.0, strength=0.25)
    if part == 'head' and look == 'mono':
        add_scales(m, scale=40.0, strength=0.12)  # finer scales on the head
    return m


# ---- models ------------------------------------------------------------------------
def head_model(m, look):
    # one smooth teardrop: a round skull narrowing to a soft snout (+X)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.42, location=(0, 0, 0), segments=128, ring_count=64)
    skull = bpy.context.active_object
    for v in skull.data.vertices:
        x, y, z = v.co
        k = max(0.0, x / 0.42)  # 0 at the middle .. 1 at the snout tip
        v.co.y = y * (1 - 0.3 * k * k)
        v.co.z = z * (0.8 - 0.18 * k)
        v.co.x = x * (1.08 if x > 0 else 1.0)
        if z > 0 and abs(y) > 0.18 and -0.1 < x < 0.25:  # a faint brow ridge over each eye
            v.co.z += 0.02 * math.exp(-((x - 0.1) / 0.12) ** 2)
    skull.location = (-0.02, 0, 0.3)
    skull = B.smooth(skull)
    skull.data.materials.append(m)
    crease = B.mat('crease', '#cfcfcf', rough=0.5)
    for sgn in (-1, 1):
        B.sphere(0.018, (0.33, sgn * 0.055, 0.465), crease, scale=(1, 0.7, 0.5), seg=24)  # nostrils, on the snout
    if look == 'night':  # a glowing core inside the frosted shell
        B.sphere(0.24, (0, 0, 0.3), B.mat('hcore', '#e2e2e2', rough=0.25, coat=1.0, emission='#ffffff', emit_strength=0.25), scale=(1.15, 1, 0.8))
    return skull


def body_model(m, look):
    B.sphere(0.42, (0, 0, 0.36), m, scale=(1.0, 1.0, 0.84), seg=96)
    if look == 'night':
        B.sphere(0.24, (0, 0, 0.36), B.mat('bcore', '#e2e2e2', rough=0.25, coat=1.0, emission='#ffffff', emit_strength=0.25))


def eyes_model(scared):
    white = B.mat('eyewhite', '#ffffff', rough=0.12, coat=1.0, emission='#ffffff', emit_strength=0.55)
    pupil = B.mat('pupil', '#14182b', rough=0.08, coat=1.0)
    glint = B.mat('glint', '#ffffff', emission='#ffffff', emit_strength=6.0)
    for sgn in (-1, 1):
        cx, cy, cz = 0.13, sgn * 0.2, 0.5
        B.sphere(0.135, (cx, cy, cz), white, scale=(1, 1, 0.75), seg=64)
        pr = 0.042 if scared else 0.08
        B.sphere(pr, (cx + 0.03, cy, cz + 0.085), pupil, scale=(1, 1, 0.4), seg=48)  # looks ahead
        B.sphere(0.02, (cx + 0.005, cy - 0.03, cz + 0.12), glint, seg=24)  # catch-lights
        B.sphere(0.009, (cx + 0.065, cy + 0.025, cz + 0.12), glint, seg=16)


# ---- bake + pack ----------------------------------------------------------------------
def bake(name, fn):
    studio()
    fn()
    B.render(name)


def main():
    os.makedirs(TMP, exist_ok=True)
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    jobs = {}
    for look in ('day', 'night', 'mono', 'desert', 'rain'):  # U-1: one snake per world
        pre = f'{look}_'
        jobs[pre + 'snake_head'] = (lambda lk=look: head_model(look_material(lk, 'head'), lk))
        jobs[pre + 'snake_body'] = (lambda lk=look: body_model(look_material(lk, 'body'), lk))
    jobs['snake_eyes'] = lambda: eyes_model(False)
    jobs['snake_eyes_scared'] = lambda: eyes_model(True)
    for name, fn in jobs.items():
        if not only or name in only:
            bake(name, fn)
    pack()


def pack():
    from PIL import Image
    names = sorted(n[:-4] for n in os.listdir(TMP) if n.endswith('.png'))
    cols = 4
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
    # E-9: WebP q95 — the sprites are white/grey (tinted in game) and the eyes
    # small, so lossy chroma costs nothing visible (max error 12/255), 1.4 → 0.16 MB
    atlas.save(os.path.join(B.OUT_DIR, 'snake.webp'), 'WEBP', quality=95, method=6, alpha_quality=100)
    with open(os.path.join(B.OUT_DIR, 'snake.json'), 'w') as f:
        json.dump({'tile': RES, 'frames': frames}, f, indent=1, sort_keys=True)
    print(f'snake atlas {atlas.size[0]}x{atlas.size[1]} with {len(names)} sprites')


if __name__ == '__main__':
    main()
