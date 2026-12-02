"""The launch film's 3D, in Blender: the MacBook Pro 14-inch model (its
path from tools/launch.sh, never kept in the repository), space black, out
of pure black, its display showing the screen frames, the whole timeline
in one process.

    blender -b --factory-startup --python tools/launch/macbook.py -- \
        <model.glb> <screen frames dir> <out dir> key=value...

Keys (seconds, from tools/launch.sh, which owns the timeline):
  n       screen frames (NNNN.png, 1-based), played at 30 fps
  start   when the screen's frame 1 starts to play (held before); the lid
          settles a second later, as the reel's panel appears
  glow    when the screen first lights, the lid barely open
  pull    the screen run ends: a dip to black, then the typeface's beat
  keys    comma-separated: when each key of NANOSANS goes down
  type_frames, type_n   the type reel's frames, played on the display
          from `pull` until `match`
  n_box   x0,y0,x1,y1: the N's box on the type reel's frames, in pixels
  hand    the overlay's vector letter has taken over from the display
  match   it dissolves to the display's own corner (`arc`: where the
          arcs sit in the frame, x,y,radius in pixels)
  handover  a file for the overlay: the display's place in the frame for
          the frames before `hand`
  comp    a dip to black, then the comparison
  close   the lid closes and the light falls away for the end card
  total   the film's length
  preview 1: 640x360, every 2nd frame, fewer samples
  stills  comma-separated seconds: those moments alone, as still-<s>.png
  range   a-b: those frames alone, timed (to measure a stretch)
  debug   side: the lid closed, from the side (to check the hinge)
  off     comma-separated lights left dark; py: a Python file run before
          rendering; bloom: 1 for the compositor's bloom (to try things)

What happens, in order. The opening, out of black: a macro along the shut
laptop's front edge as a thin light glides along it (then a dip to black);
low at the front lip as the lid cracks open, the screen's glow spilling
over the keys; the lid rising the rest of the way as the camera pulls back
and round to the three-quarter view, settling as the panel appears. Then
the camera eases into the display and drifts while the screen frames play;
dips to black and comes up low over the backlit keys as N A N O S A N S is
typed on them, each key going down; rises to the screen, where the word
appears in the app's new typeface, Nanosans, as it is typed, and pushes
into the N's corner, where tools/launch/overlay.swift draws the letter
and its softened corner, then dissolves to the display's own corner. A dip
to black, then the laptop on the left of the frame (tools/launch.sh puts the comparison on the right); the
lid closes and the light falls away.
"""
import math
import os
import sys
import time

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
model, frames_dir, out_dir = argv[:3]
opt = dict(a.split("=", 1) for a in argv[3:])
n = int(opt["n"])
start = float(opt["start"])
glow_from = float(opt.get("glow", "3.3"))
pull = float(opt["pull"])
comp = float(opt["comp"])
close = float(opt["close"])
total = float(opt["total"])
preview = opt.get("preview", "0") == "1"
stills = [float(s) for s in opt.get("stills", "").split(",") if s]
debug = opt.get("debug", "")
fps = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=model)

# The model's names are random strings; these are its parts.
LID = "RcexTyyhpuJYATQ"         # the empty every lid part hangs under
DISPLAY = "tfTbkkzhxqpKRgC"     # the display's mesh (UVs 0..1, emissive)
# The lid closes flush onto the deck turning 110.01 degrees about X
# through this point (y, z): worked out from the display's plane and the
# lid shell meeting the base's front edge, its bezel 0.4 mm above the deck.
HINGE = (0.10747, -0.00074)
OPEN_ANGLE = math.radians(110.01)


def bezier(x1, y1, x2, y2):
    """CSS's cubic-bezier: a function from 0..1 to 0..1."""
    def at(t, a, b):
        return 3 * a * t * (1 - t) ** 2 + 3 * b * t * t * (1 - t) + t ** 3

    def ease(x):
        if x <= 0:
            return 0.0
        if x >= 1:
            return 1.0
        lo, hi = 0.0, 1.0
        for _ in range(40):
            mid = (lo + hi) / 2
            if at(mid, x1, x2) < x:
                lo = mid
            else:
                hi = mid
        return at((lo + hi) / 2, y1, y2)
    return ease


inout = bezier(0.65, 0, 0.35, 1)          # moves that start from rest
linear_ = lambda x: x  # noqa: E731
gentle = bezier(0.45, 0, 0.55, 1)         # slow, even moves


def span(t, a, b, ease=inout):
    """0 before a, 1 after b, eased between."""
    if b <= a:
        return 1.0 if t >= b else 0.0
    return ease((t - a) / (b - a))


def mix(a, b, k):
    return tuple(x + (y - x) * k for x, y in zip(a, b))


# The timeline's other moments.
settle = start + 1.0                      # the lid settles as the panel appears
edge_to = 2.7                             # the edge macro, then a dip to black
reveal_from = 5.4                         # the camera leaves the gap
push_from, push_to = settle + 0.8, settle + 2.8   # a beat on the hero, the title
lid_shut_from, lid_shut_to = close + 0.1, close + 1.6

# The lid turns about the hinge: a pivot there, the lid under it.
lid = bpy.data.objects[LID]
pivot = bpy.data.objects.new("Hinge", None)
scene.collection.objects.link(pivot)
pivot.location = (0, HINGE[0], HINGE[1])
bpy.context.view_layer.update()
keep = lid.matrix_world.copy()
lid.parent = pivot
lid.matrix_world = keep


def lid_open(t):
    """How open the lid is, 0 (shut) to 1: it cracks open slowly to about
    14 degrees (the gap), then rises the rest of the way and settles."""
    if t < lid_shut_from:
        crack = 0.13 * span(t, edge_to + 0.25, reveal_from + 0.4, gentle)
        rise = 0.87 * span(t, reveal_from - 0.1, settle, bezier(0.45, 0, 0.2, 1))
        return crack + rise
    return 1 - span(t, lid_shut_from, lid_shut_to, bezier(0.45, 0, 0.25, 1))


# Space black: the aluminium (the materials with a metal map) anodised to a
# deep near-black, still metal and a little rough. Its bead-blast normal
# map sparkled in Eevee; it is too fine to see at this size, so it goes.
for m in bpy.data.materials:
    nodes = m.node_tree.nodes if m.node_tree else []
    p = next((x for x in nodes if x.type == "BSDF_PRINCIPLED"), None)
    if not p:
        continue
    if any(x.type == "NORMAL_MAP" for x in nodes):
        for link in list(p.inputs["Base Color"].links):
            m.node_tree.links.remove(link)
        p.inputs["Base Color"].default_value = (0.022, 0.023, 0.026, 1)
        # Its roughness and metal maps are bead-blast noise too: under the
        # strips they read as grain on the palm rest. Even values instead.
        for socket in ("Normal", "Roughness", "Metallic"):
            for link in list(p.inputs[socket].links):
                m.node_tree.links.remove(link)
        p.inputs["Roughness"].default_value = 0.42
        p.inputs["Metallic"].default_value = 1.0

# The display: the screen frames as an image sequence, lit by itself,
# behind a faintly glossy glass. Where the frame is black the display is
# black: nothing lifts it (the world is black; only the lights glint).
display = bpy.data.objects[DISPLAY]
mat = bpy.data.materials.new("LaunchDisplay")
nt = mat.node_tree
for node in list(nt.nodes):
    if node.type != "OUTPUT_MATERIAL":
        nt.nodes.remove(node)
mout = next(x for x in nt.nodes if x.type == "OUTPUT_MATERIAL")
bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
bsdf.inputs["Roughness"].default_value = 0.2
bsdf.inputs["Specular IOR Level"].default_value = 0.03
tex = nt.nodes.new("ShaderNodeTexImage")
uv = nt.nodes.new("ShaderNodeUVMap")
uv.uv_map = display.data.uv_layers.active.name
img = bpy.data.images.load(os.path.join(frames_dir, "0001.png"))
img.source = "SEQUENCE" if n > 1 else "FILE"
img.colorspace_settings.name = "sRGB"
tex.image = img
tex.interpolation = "Linear"
tex.extension = "EXTEND"
nt.links.new(uv.outputs["UV"], tex.inputs["Vector"])
nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
nt.links.new(bsdf.outputs["BSDF"], mout.inputs["Surface"])
display.material_slots[0].material = mat
# The display lights its own glass; the light on the keys is the area
# light below, which follows it.
display.visible_diffuse = False
glow = bsdf.inputs["Emission Strength"]


# The keyboard's backlight: the legends (their own thin layer over the
# keys) glow a soft cool white, and a faint light under the lid's shadow
# washes the key wells round them (the halo; bloom adds the rest).
legends = bpy.data.materials["quuXrfeUujYrUMo"]
lp = next(x for x in legends.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
lp.inputs["Emission Color"].default_value = (0.8, 0.87, 1.0, 1)
backlight = lp.inputs["Emission Strength"]
BACKLIGHT = 1.5


def screen_frame(t):
    """The screen frame shown at t (1-based): the first held before
    `start`, the last held after the frames run out."""
    return max(1, min(n, 1 + int(round((t - start) * fps))))


def screen_on(t):
    """The display's brightness, 0..1: it comes on as the lid cracks open
    and goes off as it shuts."""
    if t < lid_shut_from:
        return span(t, glow_from, glow_from + 1.4, bezier(0.4, 0, 0.2, 1))
    return 1 - span(t, lid_shut_from, lid_shut_from + 0.9)


# The floor: pure black, a faint gloss under the laptop (its reflection)
# that falls off to nothing within a hand's width or two. No light reaches it.
bottom = min((o.matrix_world @ Vector(c)).z for o in bpy.data.objects if o.type == "MESH" for c in o.bound_box)
bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, bottom))
floor = bpy.context.object
fm = bpy.data.materials.new("Floor")
fn = fm.node_tree.nodes
fl = fm.node_tree.links
fb = fn["Principled BSDF"]
fb.inputs["Base Color"].default_value = (0, 0, 0, 1)
fb.inputs["Roughness"].default_value = 0.04
coords = fn.new("ShaderNodeTexCoord")
mapping = fn.new("ShaderNodeMapping")
mapping.inputs["Scale"].default_value = (1 / 0.45, 1 / 0.38, 1)
mapping.inputs["Location"].default_value = (0, 0.0, 0)
grad = fn.new("ShaderNodeTexGradient")
grad.gradient_type = "SPHERICAL"
ramp = fn.new("ShaderNodeValToRGB")
ramp.color_ramp.interpolation = "EASE"
ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
ramp.color_ramp.elements[1].position = 0.8
ramp.color_ramp.elements[1].color = (0.12, 0.12, 0.12, 1)
fl.new(coords.outputs["Object"], mapping.inputs["Vector"])
fl.new(mapping.outputs["Vector"], grad.inputs["Vector"])
# The same patch of gloss under the word (4 m to the right, below).
mapping2 = fn.new("ShaderNodeMapping")
mapping2.inputs["Scale"].default_value = (1 / 0.9, 1 / 0.38, 1)
mapping2.inputs["Location"].default_value = (-4.0 / 0.9, 0.0, 0)
grad2 = fn.new("ShaderNodeTexGradient")
grad2.gradient_type = "SPHERICAL"
both = fn.new("ShaderNodeMath")
both.operation = "MAXIMUM"
fl.new(coords.outputs["Object"], mapping2.inputs["Vector"])
fl.new(mapping2.outputs["Vector"], grad2.inputs["Vector"])
fl.new(grad.outputs["Fac"], both.inputs[0])
fl.new(grad2.outputs["Fac"], both.inputs[1])
fl.new(both.outputs["Value"], ramp.inputs["Fac"])
fl.new(ramp.outputs["Color"], fb.inputs["Specular IOR Level"])
floor.data.materials.append(fm)

# The world: black to the camera, but the metal sees a few soft cards in
# it (a softbox above the front, a strip to each side), so the space black
# shows its form through reflections, as in a studio, with nothing in frame
# but the laptop. The floor's reflections look back and up, where it is
# black.
world = bpy.data.worlds.new("Black")
if world.node_tree is None:
    world.use_nodes = True
world.color = (0, 0, 0)
wn = world.node_tree.nodes
wl = world.node_tree.links
for x in list(wn):
    wn.remove(x)
wout = wn.new("ShaderNodeOutputWorld")
wdir = wn.new("ShaderNodeTexCoord")
cards = None
for centre_dir, inner, outer, power in [
        ((0.0, -0.55, 1.0), 0.985, 0.94, 1.6),     # the softbox above the front
        ((-1.0, -0.35, 0.3), 0.995, 0.975, 1.1),   # a strip on the left
        ((1.0, -0.2, 0.25), 0.995, 0.975, 0.9)]:   # a strip on the right
    dot = wn.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = Vector(centre_dir).normalized()
    wl.new(wdir.outputs["Generated"], dot.inputs[0])
    soft = wn.new("ShaderNodeMapRange")
    soft.interpolation_type = "SMOOTHSTEP"
    soft.inputs["From Min"].default_value = outer
    soft.inputs["From Max"].default_value = inner
    soft.inputs["To Max"].default_value = power
    wl.new(dot.outputs["Value"], soft.inputs["Value"])
    if cards is None:
        cards = soft.outputs["Result"]
    else:
        add = wn.new("ShaderNodeMath")
        wl.new(cards, add.inputs[0])
        wl.new(soft.outputs["Result"], add.inputs[1])
        cards = add.outputs["Value"]
level = wn.new("ShaderNodeMath")       # keyed: the cards dim with the lights
level.operation = "MULTIPLY"
wl.new(cards, level.inputs[0])
world_level = level.inputs[1]
env = wn.new("ShaderNodeBackground")
env.inputs["Color"].default_value = (0.9, 0.93, 1.0, 1)
wl.new(level.outputs["Value"], env.inputs["Strength"])
black = wn.new("ShaderNodeBackground")
black.inputs["Color"].default_value = (0, 0, 0, 1)
black.inputs["Strength"].default_value = 0
path = wn.new("ShaderNodeLightPath")
pick = wn.new("ShaderNodeMixShader")
wl.new(path.outputs["Is Camera Ray"], pick.inputs["Fac"])
wl.new(env.outputs["Background"], pick.inputs[1])
wl.new(black.outputs["Background"], pick.inputs[2])
wl.new(pick.outputs["Shader"], wout.inputs["Surface"])
scene.world = world

# The light: edges, not fill. Thin strips high behind and to each side
# draw the silhouette (the lid's top edge, the base's sides); a faint soft
# key from above the front keeps the deck from going flat black; the
# screen's own glow does the rest. A thin "sweep" glides along the front
# edge for the opening macro.
aim = Vector((0, 0.03, 0.05))
lights = []


def light(name, loc, power, colour, size, size_y=None, at=None):
    d = bpy.data.lights.new(name, "AREA")
    d.energy = power
    d.color = colour
    if size_y:
        d.shape = "RECTANGLE"
        d.size = size
        d.size_y = size_y
    else:
        d.size = size
    o = bpy.data.objects.new(name, d)
    o.location = loc
    scene.collection.objects.link(o)
    o.rotation_euler = ((at or aim) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    lights.append((d, power))
    return o


studio = [
    # Low behind the lid: its top edge and sides against the black. The lid
    # hides it from the deck, so the deck never mirrors it.
    light("Back", (0.0, 0.7, 0.24), 45, (0.8, 0.87, 1.0), 0.9, 0.04, at=Vector((0, 0.18, 0.17))),
    # Long strips low at each side: gradients along the chamfers and the
    # hinge. Low, so the deck (a dark mirror) doesn't show them to the
    # camera as a sheet of grey.
    light("RimL", (-0.85, -0.05, 0.07), 30, (0.8, 0.87, 1.0), 0.04, 0.8),
    light("RimR", (0.85, 0.25, 0.08), 34, (1.0, 0.95, 0.9), 0.04, 0.8),
    # A faint soft key from above the front, so the deck isn't a hole.
    light("Key", (-0.2, -0.35, 0.9), 6, (1.0, 0.97, 0.93), 0.8),
]
# The opening's sweep: a thin light low in front, gliding along x.
sweep = light("Sweep", (0.5, -0.42, 0.12), 0, (1.0, 0.98, 0.95), 0.03, 0.9,
              at=Vector((0, -0.11, 0.0)))
sweep.data.shape = "RECTANGLE"
sweep.data.size, sweep.data.size_y = 0.012, 0.45
lights.pop()   # the sweep's power is its own, keyed below
studio.append(sweep)

# The screen's light on the keys: an area light the size of the display,
# just in front of it, turning with the lid, the colour of its picture.
bpy.context.view_layer.update()
mw = display.matrix_world
centre = mw @ (sum((Vector(c) for c in display.bound_box), Vector()) / 8)
normal = Vector()
for p in display.data.polygons:
    normal += mw.to_3x3() @ p.normal * p.area
normal.normalize()
up = normal.cross(Vector((1, 0, 0))).normalized()   # up the display
if up.z < 0:
    up = -up
disp_h = 0.1956
sd = bpy.data.lights.new("Screen", "AREA")
sd.shape = "RECTANGLE"
sd.size, sd.size_y = 0.29, 0.18
sd.color = (0.78, 0.8, 0.86)
sd.energy = 0
sd.use_shadow = True
screen_light = bpy.data.objects.new("Screen", sd)
scene.collection.objects.link(screen_light)
screen_light.location = centre + normal * 0.004
screen_light.rotation_euler = normal.to_track_quat("-Z", "Y").to_euler()
keep = screen_light.matrix_world.copy()
screen_light.parent = pivot
screen_light.matrix_world = keep
SCREEN_POWER = 3.0
# Mostly diffuse: the keys catch it; the metal deck mirrors only a little.
sd.specular_factor = 0.3

# The floor has no light: it only reflects the laptop. Nor does the
# display's glass: at a grazing angle it mirrored the strips as clipped
# white patches (it still catches the world's soft cards, faintly).
not_floor = bpy.data.collections.new("NotFloor")
not_floor.objects.link(floor)
not_floor.objects.link(display)
for co in not_floor.collection_objects:
    co.light_linking.link_state = "EXCLUDE"
for o in studio + [screen_light]:
    o.light_linking.receiver_collection = not_floor


hd = bpy.data.lights.new("Halo", "AREA")
hd.shape = "RECTANGLE"
hd.size, hd.size_y = 0.27, 0.1
hd.color = (0.8, 0.87, 1.0)
hd.energy = 0
halo = bpy.data.objects.new("Halo", hd)
scene.collection.objects.link(halo)
halo.location = (0, 0.037, 0.012)
halo.light_linking.receiver_collection = not_floor
HALO = 0.1


# The typeface's beat, "typed on the machine itself": the keys N A N O S A
# N S go down one after another (`keys`: when, from the type reel's cues)
# while the display shows the type reel (`type_frames`, from `pull`), the
# word appearing as it's typed; the camera rises from the keys to the
# screen and pushes into the N's top left corner until tools/launch/
# overlay.swift takes over (`hand`) with the letter drawn as vectors; at
# `match` it dissolves to the same corner on the display itself.
key_times = [float(x) for x in opt.get("keys", "").split(",") if x]
TYPED = "NANOSANS"


def islands(o):
    """An object's loose parts: (world box low, high, vertex indices)."""
    me = o.data
    parent = list(range(len(me.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    groups = {}
    for v in range(len(me.vertices)):
        groups.setdefault(find(v), []).append(v)
    out = []
    for vs in groups.values():
        ps = [o.matrix_world @ me.vertices[v].co for v in vs]
        out.append((Vector([min(q[k] for q in ps) for k in range(3)]), Vector([max(q[k] for q in ps) for k in range(3)]), vs))
    return out


def take(o, vs, name):
    """A new object of `o`'s vertices `vs` (and their faces), unparented
    where it stands; the rest left in `o`."""
    import bmesh
    keep = set(vs)
    new = o.copy()
    new.data = o.data.copy()
    new.name = name
    scene.collection.objects.link(new)
    bm = bmesh.new()
    bm.from_mesh(new.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(new.data)
    bm.free()
    world = new.matrix_world.copy()
    new.parent = None
    new.matrix_world = world
    return new


def cut(o, vs_all):
    """`o` without the vertices `vs_all`."""
    import bmesh
    gone = set(vs_all)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index in gone], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


# The letter keys, found by the keyboard's own geometry: rows by depth,
# keys by x. The rows of 16.5 mm keys, front to back, are Z, A, Q, the
# number row and the function row; in each, the letters in US order after
# the wide key (shift, caps lock, tab).
KEY_ROWS = {"Z": "ZXCVBNM", "A": "ASDFGHJKL", "Q": "QWERTYUIOP"}
caps_obj = bpy.data.objects["LsmCMkPRBVEEGpg"]
legend_obj = bpy.data.objects["wyClPAIazRlKQnt"]
body_obj = bpy.data.objects["dAVNlHAHYLbkxrB"]
caps = islands(caps_obj)
keys_found = {}
rows = {}
for lo, hi, vs in caps:
    w = hi - lo
    if 0.015 < w.x < 0.018 and 0.015 < w.y < 0.017:
        c = (lo + hi) / 2
        rows.setdefault(round(c.y * 1000 / 5), {})[round(c.x * 1000)] = c
by_depth = [rows[k] for k in sorted(rows) if len(rows[k]) >= 8]
for row_name, row in zip("ZAQ", by_depth):
    for letter, x in zip(KEY_ROWS[row_name], sorted(row)):
        keys_found[letter] = row[x]


def near(lo, hi, c, half=0.0085):
    m = (lo + hi) / 2
    return abs(m.x - c.x) < half and abs(m.y - c.y) < half


pressed = {}
if key_times:
    took = {caps_obj: [], legend_obj: [], body_obj: []}
    parts_of = {o: islands(o) for o in (legend_obj, body_obj)}
    parts_of[caps_obj] = caps
    for letter in sorted(set(TYPED)):
        c = keys_found[letter]
        objs = []
        for o, kind in ((caps_obj, "cap"), (body_obj, "body"), (legend_obj, "legend")):
            vs = [v for lo, hi, ivs in parts_of[o] if near(lo, hi, c) and (hi - lo).x < 0.018 for v in ivs]
            if vs:
                objs.append((kind, take(o, vs, f"Key{letter}-{kind}")))
                took[o] += vs
        legend_new = next(o for kind, o in objs if kind == "legend")
        lm = legends.copy()
        legend_new.material_slots[0].material = lm
        flare = next(x for x in lm.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs["Emission Strength"]
        # A small light over the key, flashing as it goes down: the legend
        # flaring lights the cap and the well round it.
        fd = bpy.data.lights.new(f"Key{letter}-flash", "AREA")
        fd.size = 0.016
        fd.color = (0.8, 0.87, 1.0)
        fd.energy = 0
        fo = bpy.data.objects.new(fd.name, fd)
        scene.collection.objects.link(fo)
        fo.location = (c.x, c.y, c.z + 0.006)
        fo.light_linking.receiver_collection = not_floor
        pressed[letter] = ([(o, o.location.z) for _, o in objs], flare, c, fd)
    for o, vs in took.items():
        cut(o, vs)
KEY_TRAVEL = 0.0011
FLARE = 2.4


def key_press(t, letter):
    """How far down a letter's key is, 0..1: down fast, up a little slower,
    at each of its presses."""
    k = 0.0
    for at, ch in zip(key_times, TYPED):
        if ch == letter and at - 0.02 <= t < at + 0.35:
            x = t - at
            k = max(k, bezier(0.3, 0, 0.2, 1)(x / 0.07) if x < 0.07 else 1 - bezier(0.4, 0, 0.3, 1)((x - 0.1) / 0.2) if x > 0.1 else 1)
    return k


def key_flare(t, letter):
    """A letter's legend flaring as it is pressed, fading after."""
    k = 0.0
    for at, ch in zip(key_times, TYPED):
        if ch == letter and at - 0.02 <= t < at + 0.6:
            k = max(k, span(t, at - 0.02, at + 0.05, linear_) * (1 - span(t, at + 0.08, at + 0.55, gentle)))
    return k


# The display's second picture: the type reel, played from `pull`, shown
# until `match` (the corner after is the desktop again).
type_dir = opt.get("type_frames", "")
type_n = int(opt.get("type_n", "1"))
hand = float(opt.get("hand", str(comp)))
match = float(opt.get("match", str(comp)))
tex2 = nt.nodes.new("ShaderNodeTexImage")
if type_dir:
    img2 = bpy.data.images.load(os.path.join(type_dir, "0001.png"))
    img2.source = "SEQUENCE" if type_n > 1 else "FILE"
    tex2.image = img2
tex2.interpolation = "Linear"
tex2.extension = "EXTEND"
tex2.image_user.frame_start = 1
tex2.image_user.frame_duration = 1
tex2.image_user.use_auto_refresh = True
nt.links.new(uv.outputs["UV"], tex2.inputs["Vector"])
pick_src = nt.nodes.new("ShaderNodeMix")
pick_src.data_type = "RGBA"
nt.links.new(tex.outputs["Color"], pick_src.inputs["A"])
nt.links.new(tex2.outputs["Color"], pick_src.inputs["B"])
nt.links.new(pick_src.outputs["Result"], bsdf.inputs["Emission Color"])
src_fac = pick_src.inputs["Factor"]

# The display's corner, close: the film tool's bare desktop drawn sharp
# (`corner_frame`: `--scale=16 --view=`, the stage's `corner_view` points,
# x,y,w,h on 1512x982), shown on its part of the display for the corner
# shot only (from just before `match` to `comp`); at 1.5 pixels a point
# the texture was blown up eight times there.
corner_path = opt.get("corner_frame", "")
cv = [float(x) for x in opt.get("corner_view", "0,0,160,100").split(",")]
tex3 = nt.nodes.new("ShaderNodeTexImage")
if corner_path:
    tex3.image = bpy.data.images.load(corner_path)
    tex3.image.colorspace_settings.name = "sRGB"
tex3.interpolation = "Cubic"
tex3.extension = "EXTEND"
to_crop = nt.nodes.new("ShaderNodeMapping")
to_crop.vector_type = "POINT"
# (u, v) on the screen to (u, v) on the crop: v counts up from the bottom.
to_crop.inputs["Scale"].default_value = (1512 / cv[2], 982 / cv[3], 1)
to_crop.inputs["Location"].default_value = (-cv[0] / cv[2], -(982 - cv[1] - cv[3]) / cv[3], 0)
nt.links.new(uv.outputs["UV"], to_crop.inputs["Vector"])
nt.links.new(to_crop.outputs["Vector"], tex3.inputs["Vector"])
pick_corner = nt.nodes.new("ShaderNodeMix")
pick_corner.data_type = "RGBA"
nt.links.new(pick_src.outputs["Result"], pick_corner.inputs["A"])
nt.links.new(tex3.outputs["Color"], pick_corner.inputs["B"])
nt.links.new(pick_corner.outputs["Result"], bsdf.inputs["Emission Color"])
corner_fac = pick_corner.inputs["Factor"]
glass = bsdf.inputs["Specular IOR Level"]


def screen_light_share(t):
    """How much of the screen's usual light it gives: on the type reel, a
    black screen getting brighter with each letter typed."""
    if not showing_type(t):
        return 1.0
    typed = sum(1 for at in key_times if at <= t) / max(1, len(key_times))
    return 0.08 + 0.3 * typed


def corner_shot(t):
    """The corner shot, close on the display: its sharp desktop, and no
    gloss on the glass (it lifted the dark desktop to a milky grey)."""
    return 1.0 if corner_path and match - 0.05 <= t < comp else 0.0


def type_frame(t):
    return max(1, min(type_n, 1 + int(round((t - pull) * fps))))


def showing_type(t):
    return 1.0 if type_dir and pull <= t < match else 0.0


# The display's plane: a point's (u, v) on it to the world, fitted from
# its mesh (UVs 0..1 across the picture).
def uv_to_world():
    import numpy as np
    me = display.data
    uvl = me.uv_layers.active.data
    rows_, cols = [], []
    for loop in me.loops:
        u, v = uvl[loop.index].uv
        rows_.append((u, v, 1.0))
        cols.append(tuple(display.matrix_world @ me.vertices[loop.vertex_index].co))
    A, B = np.array(rows_), np.array(cols)
    sol, *_ = np.linalg.lstsq(A, B, rcond=None)
    return lambda u, v: Vector(tuple(np.array((u, v, 1.0)) @ sol))


display_at = uv_to_world()
# The N's top left corner on the type reel's frames (`n_box`: its box in
# the frame's pixels, x0 y0 x1 y1, measured by tools/launch/overlay.swift),
# and the arc its corner turns on (0.0173 em; the cap height is 0.5342 em).
n_box = [float(x) for x in opt.get("n_box", "0,0,1,1").split(",")]
TW, TH = 2268.0, 1473.0
n_tl = display_at(n_box[0] / TW, 1 - n_box[1] / TH)
n_cap = (display_at(0, 1 - n_box[1] / TH) - display_at(0, 1 - n_box[3] / TH)).length
# The display's own top left corner, and its curve, for the match.
dverts = [display.matrix_world @ v.co for v in display.data.vertices]
right_v = Vector((1, 0, 0))
ox = min(v.dot(right_v) for v in dverts)
oy = max(v.dot(up) for v in dverts)
dmin = min(math.hypot(v.dot(right_v) - ox, v.dot(up) - oy) for v in dverts)
disp_r = dmin / (math.sqrt(2) - 1)
disp_arc = right_v * (ox + disp_r) + up * (oy - disp_r) + normal * normal.dot(dverts[0])
# Where the arcs land in the frame for the match: centre (pixels) and radius.
ARC = [float(x) for x in opt.get("arc", "860,600,300").split(",")]


def keys_on(t):
    """The backlight, 0..1: it answers the screen a beat after its glow
    spills out, and fades as the lid shuts."""
    if t < lid_shut_from:
        return span(t, glow_from + 0.8, glow_from + 2.2, bezier(0.4, 0, 0.2, 1))
    return 1 - span(t, lid_shut_from, lid_shut_from + 1.0)


def lights_level(t):
    """The studio's light: out of black for the opening (the edge macro
    lit by the sweep alone, the gap by the screen and a little rim), full
    by the hero view, falling to 0.02 for the end card (the shut lid a
    dark slab under the type)."""
    up_ = 0.25 + 0.75 * span(t, reveal_from - 0.3, settle - 0.3, gentle)
    if t < edge_to:
        up_ = 0.08
    elif pull <= t < comp:
        # The typeface's beat: the keys lit by their backlight and the
        # screen; up a little for the display's corner, so the bezel and
        # the lid's edge read.
        up_ = 0.1 + 0.5 * span(t, match - 0.3, match + 0.5, gentle)
    # Down while the lid closes: lit, the shutting lid mirrored the back
    # light at the camera in a white flash.
    return up_ * (1 - 0.98 * span(t, close, close + 1.1))


def sweep_at(t):
    """The sweep's x and power: it glides right to left across the front
    edge through the edge macro, then is gone."""
    k = span(t, 0.0, edge_to, gentle)
    return 0.42 - 0.84 * k, (150 if t < edge_to else 0)


def exposure(t):
    """The film's exposure (stops): up out of black, and a dip to black at
    each of the cuts that have one (after the edge macro, after the screen
    run, before the comparison); the end's fade is tools/launch.sh's."""
    k = span(t, 0.0, 1.0, gentle)
    for cut in (edge_to, pull, comp):
        if t < cut:
            k *= 1 - span(t, cut - 0.45, cut, gentle)
            break
        k = span(t, cut, cut + 0.55, gentle)
    return max(-12.0, math.log2(max(k, 1e-6)))


# The camera: a position and a point it looks at (and focuses on), eased
# between poses; real depth of field on the macros, none to speak of after.
cd = bpy.data.cameras.new("Camera")
cd.sensor_width = 36
cd.clip_start = 0.005
cd.dof.use_dof = True
cam = bpy.data.objects.new("Camera", cd)
scene.collection.objects.link(cam)
scene.camera = cam
target = bpy.data.objects.new("Target", None)
scene.collection.objects.link(target)
cd.dof.focus_object = target
track = cam.constraints.new("TRACK_TO")
track.target = target
track.track_axis = "TRACK_NEGATIVE_Z"
track.up_axis = "UP_Y"


def facing(fill, lens, side=0.0, lift=0.0, look=(0, 0)):
    """A pose square-ish to the display: its height `fill` of the frame's,
    the camera `side` metres to the right and `lift` up of its axis, aimed
    `look` (right, up) metres off the display's centre."""
    v_fov = 2 * math.atan(36 / (16 / 9) / 2 / lens)
    dist = disp_h / fill / 2 / math.tan(v_fov / 2)
    at = centre + Vector((look[0], 0, 0)) + up * look[1]
    loc = centre + normal * dist + Vector((side, 0, 0)) + up * lift
    return (tuple(loc), tuple(at), lens)


def placed(loc, subject, x, y=0.5, lens=50):
    """A pose from `loc` that puts `subject` at (x, y) of the frame (0..1
    from the left and the top)."""
    loc, subject = Vector(loc), Vector(subject)
    ahead = (subject - loc).normalized()
    right = ahead.cross(Vector((0, 0, 1))).normalized()
    upv = right.cross(ahead)
    dist = (subject - loc).length
    hw = math.tan(math.atan(18 / lens)) * dist
    at = subject + right * (0.5 - x) * 2 * hw + upv * (y - 0.5) * 2 * hw * 9 / 16
    return (tuple(loc), tuple(at), lens)


# Poses: (where the camera is, what it looks at, lens mm).
laptop = (0.0, 0.03, 0.07)
# The edge: low off the front right corner, along the front edge and the
# seam (sharp near the corner, falling away), a slow creep along it.
edge_a = ((0.44, -0.37, 0.03), (0.075, -0.112, 0.0), 85)
edge_b = ((0.41, -0.375, 0.027), (0.035, -0.112, 0.0), 85)
# The gap: low at the front right corner, across the wedge of light the
# lid lets out, the screen itself edge-on.
gap_a = ((0.30, -0.25, 0.015), (0.02, -0.01, 0.007), 50)
gap_b = ((0.285, -0.262, 0.017), (0.01, -0.02, 0.01), 50)
# The hero: from the front right, the laptop a little above the middle
# (the title goes under it).
hero_a = placed((0.36, -0.86, 0.29), laptop, 0.5, 0.43)
hero_b = placed((0.345, -0.84, 0.285), laptop, 0.5, 0.43)
# The screen: square to the display, nearly filling the frame's height,
# the bezel and the deck's edge still in view; a slow drift in.
near_a = facing(0.93, 50, side=0.018, lift=0.006, look=(0.0, -0.002))
near_b = facing(0.985, 50, side=0.0, lift=0.0, look=(0.0, 0.0))
# The typeface's beat. Low over the keys, gliding, the display a glow
# above; up to the screen, square to it, the word on it; then in toward the
# N's top left corner, its cap height half the frame, where the overlay
# takes over; under the overlay, the display's own top left corner, its
# curve where the letter's ends up (`ARC`), easing back a little.
keys_a = ((0.09, -0.1, 0.07), (0.0, 0.032, 0.0), 35)
keys_b = ((0.06, -0.105, 0.072), (-0.012, 0.034, 0.0), 35)
word_pose = facing(0.9, 50, look=(0.0, 0.004))
word_pose2 = facing(0.94, 50, look=(0.0, 0.004))
v_half = math.tan(math.atan(36 / (16 / 9) / 2 / 50))
hand_d = n_cap / 0.5 / (2 * v_half)
hand_at = n_tl + right_v * n_cap * 0.3 - up * n_cap * 0.3
hand_pose = (tuple(hand_at + normal * hand_d), tuple(hand_at), 50)
# The push goes on this long after `hand` (the overlay's N is on the
# display's by then), while the overlay's black comes up round it.
HAND_ON = 0.45
f_px = 50 / 36 * 1920


def arc_pose(scale):
    """Square to the display, its top left corner's arc at ARC's centre and
    radius (`scale` times further: smaller)."""
    d = disp_r * f_px / ARC[2] * scale
    at = disp_arc + right_v * ((960 - ARC[0]) / f_px * d) + up * ((ARC[1] - 540) / f_px * d)
    return (tuple(at + normal * d), tuple(at), 50)


lap_a = arc_pose(1.0)
lap_b = arc_pose(1.35)
# The comparison: from the front left, the laptop turned toward the card,
# on the left of the frame (the card is on the right).
side_a = placed((-0.62, -1.2, 0.43), laptop, 0.245, 0.53)
side_b = placed((-0.59, -1.16, 0.415), laptop, 0.245, 0.53)
# The end: from the front, higher and further, the shut laptop low in the
# frame under the end card.
end_a = placed((0.0, -1.02, 0.42), (0.0, 0.0, 0.0), 0.5, 0.80)
end_b = placed((0.0, -1.07, 0.44), (0.0, 0.0, 0.0), 0.5, 0.80)

linear = lambda x: x  # noqa: E731
shots = [
    # (from, to, pose at from, pose at to, how); a gap in time is a cut.
    (0.0, edge_to, edge_a, edge_b, linear),
    (edge_to, reveal_from, gap_a, gap_b, linear),
    (reveal_from, settle, gap_b, hero_a, bezier(0.5, 0, 0.25, 1)),
    (settle, push_from, hero_a, hero_b, linear),
    (push_from, push_to, hero_b, near_a, inout),
    (push_to, pull, near_a, near_b, bezier(0.4, 0, 0.6, 1)),
    (pull, pull + 1.25, keys_a, keys_b, linear),
    (pull + 1.25, pull + 3.0, keys_b, word_pose, inout),
    (pull + 3.0, pull + 3.6, word_pose, word_pose2, linear),
    (pull + 3.6, hand + HAND_ON, word_pose2, hand_pose, bezier(0.5, 0, 0.9, 0.7)),
    (hand + HAND_ON, comp, lap_a, lap_b, bezier(0.3, 0, 0.6, 1)),
    (comp, close, side_a, side_b, linear),
    (close, close + 1.9, side_b, end_a, inout),
    (close + 1.9, total, end_a, end_b, linear),
]


def pose_at(t):
    """Where the camera is at t: each shot a slow drift between two poses,
    or an eased move from one shot into the next."""
    for a, b, p, q, how in shots:
        if t < b or (a, b) == shots[-1][:2]:
            k = how(min(1.0, max(0.0, (t - a) / (b - a))))
            return mix(p[0], q[0], k), mix(p[1], q[1], k), p[2] + (q[2] - p[2]) * k
    return shots[-1][3]


def fstop(t):
    """Shallow on the macros, opening up to everything sharp by the hero;
    shallow again on the corners, opening as the word is revealed."""
    if t < edge_to:
        return 4.0
    if pull <= t < hand + HAND_ON:
        return 2.8 + (16 - 2.8) * span(t, pull + 1.2, pull + 2.8, gentle)
    if hand + HAND_ON <= t < comp:
        return 8.0
    return 4.0 + (32 - 4.0) * span(t, reveal_from, settle - 0.4, gentle)


def key_frame(f):
    """Keys everything that moves at frame f (1-based; t = (f-1)/fps)."""
    t = (f - 1) / fps
    pivot.rotation_euler = (OPEN_ANGLE * (1 - lid_open(t)), 0, 0)
    pivot.keyframe_insert("rotation_euler", frame=f)
    on = screen_on(t)
    glow.default_value = on
    glow.keyframe_insert("default_value", frame=f)
    sd.energy = SCREEN_POWER * on * screen_light_share(t)
    sd.keyframe_insert("energy", frame=f)
    kb = keys_on(t)
    backlight.default_value = BACKLIGHT * kb
    backlight.keyframe_insert("default_value", frame=f)
    hd.energy = HALO * kb
    hd.keyframe_insert("energy", frame=f)
    tex.image_user.frame_offset = screen_frame(t) - 1
    tex.image_user.keyframe_insert("frame_offset", frame=f)
    loc, at, lens = pose_at(t)
    cam.location = loc
    target.location = at
    cd.lens = lens
    cd.dof.aperture_fstop = fstop(t)
    cam.keyframe_insert("location", frame=f)
    target.keyframe_insert("location", frame=f)
    cd.keyframe_insert("lens", frame=f)
    cd.dof.keyframe_insert("aperture_fstop", frame=f)
    k = lights_level(t)
    for d, p in lights:
        d.energy = p * k
        d.keyframe_insert("energy", frame=f)
    x, power = sweep_at(t)
    sweep.location.x = x
    sweep.keyframe_insert("location", frame=f)
    sweep.data.energy = power
    sweep.data.keyframe_insert("energy", frame=f)
    for letter, (objs, flare, _, fd) in pressed.items():
        fd.energy = 0.004 * key_flare(t, letter)
        fd.keyframe_insert("energy", frame=f)
        down = key_press(t, letter)
        for o, z in objs:
            o.location.z = z - KEY_TRAVEL * down
            o.keyframe_insert("location", frame=f)
        flare.default_value = BACKLIGHT * kb + FLARE * key_flare(t, letter)
        flare.keyframe_insert("default_value", frame=f)
    src_fac.default_value = showing_type(t)
    src_fac.keyframe_insert("default_value", frame=f)
    corner_fac.default_value = corner_shot(t)
    corner_fac.keyframe_insert("default_value", frame=f)
    glass.default_value = 0.03 * (1 - corner_shot(t))
    glass.keyframe_insert("default_value", frame=f)
    tex2.image_user.frame_offset = type_frame(t) - 1
    tex2.image_user.keyframe_insert("frame_offset", frame=f)
    world_level.default_value = 1 - 0.98 * span(t, close, close + 1.1)
    world_level.keyframe_insert("default_value", frame=f)
    scene.view_settings.exposure = exposure(t)
    scene.view_settings.keyframe_insert("exposure", frame=f)


# The sequence's own clock stays at frame 1; frame_offset picks the frame.
tex.image_user.frame_start = 1
tex.image_user.frame_duration = 1
tex.image_user.use_auto_refresh = True
tex.image_user.use_cyclic = False

last = int(round(total * fps))
for f in range(1, last + 1):
    key_frame(f)
for a in bpy.data.actions:
    for fc in getattr(a, "fcurves", []):
        for kp in fc.keyframe_points:
            kp.interpolation = "CONSTANT"

# The handover: where the display's picture is in the frame (its (0,0),
# (1,0) and (0,1) corners, in 1920x1080 pixels, y down) for each frame from
# a little before `hand`, so the overlay's letter can sit exactly on it.
if opt.get("handover"):
    from bpy_extras.object_utils import world_to_camera_view
    with open(opt["handover"], "w") as out:
        for f in range(max(1, int((hand - 0.6) * fps)), int((hand + HAND_ON) * fps) + 2):
            scene.frame_set(f)
            pts = []
            for u, v in ((0, 0), (1, 0), (0, 1)):
                q = world_to_camera_view(scene, cam, display_at(u, v))
                pts += [q.x * 1920, (1 - q.y) * 1080]
            out.write(f"{f} " + " ".join(f"{x:.3f}" for x in pts) + "\n")

scene.frame_start = 1
scene.frame_end = last
scene.render.fps = fps
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100
scene.render.engine = "BLENDER_EEVEE"
ee = scene.eevee
ee.use_raytracing = True
ee.ray_tracing_options.resolution_scale = "1"
# Only the glossy floor and glass are ray traced; rougher surfaces (the
# anodised metal) take the black world's light, which is noiseless.
ee.ray_tracing_options.trace_max_roughness = 0.3
ee.ray_tracing_options.use_denoise = True
ee.use_shadows = True
# More shadow rays and plain AO: soft shadows and the horizon scan were
# the grain on the palm rest.
ee.shadow_ray_count = 4
ee.shadow_step_count = 12
ee.fast_gi_method = "AMBIENT_OCCLUSION_ONLY"
ee.use_bokeh_jittered = True
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.film_transparent = False
# 16 bits a channel and no dither: blacks stay 0; tools/launch.sh dithers
# once, down to the video's 8 bits.
scene.render.dither_intensity = 0
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
scene.render.image_settings.color_depth = "16"
scene.render.image_settings.compression = 15

# Bloom on the highlights (above the screen's white, so the interface's
# type stays crisp): off unless bloom=1. Blender 5.3's Bloom drew rings
# round the highlights and cost time; the halo light does the keyboard's.
if opt.get("bloom") == "1":
    comp = bpy.data.node_groups.new("Bloom", "CompositorNodeTree")
    comp.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    rl = comp.nodes.new("CompositorNodeRLayers")
    gl = comp.nodes.new("CompositorNodeGlare")
    gl.inputs["Type"].default_value = "Bloom"
    gl.inputs["Quality"].default_value = "Medium"
    gl.inputs["Threshold"].default_value = 1.0
    gl.inputs["Strength"].default_value = 0.35
    gl.inputs["Size"].default_value = 0.5
    go = comp.nodes.new("NodeGroupOutput")
    comp.links.new(rl.outputs["Image"], gl.inputs["Image"])
    comp.links.new(gl.outputs["Image"], go.inputs[0])
    scene.compositing_node_group = comp
    scene.render.use_compositing = True
else:
    scene.render.use_compositing = False

# off=Name,...: those lights dark (to see what each one does).
for name in filter(None, opt.get("off", "").split(",")):
    o = bpy.data.objects[name]
    o.data.animation_data_clear()
    o.data.energy = 0

# py=FILE: a Python file run here, before rendering (to try a setting).
if opt.get("py"):
    exec(open(opt["py"]).read())

step = 1
if preview:
    scene.render.resolution_x = 640
    scene.render.resolution_y = 360
    step = 2


def samples(t):
    """Eevee's samples: more on the opening's macros and slow highlights."""
    if hand + HAND_ON + 0.05 <= t < match - 0.05:
        return 1          # under the overlay's own drawing: never seen
    many = t < settle or pull <= t < comp
    if preview:
        return 24 if many else 16
    return 64 if many else 32


def render(f, path):
    t = (f - 1) / fps
    scene.frame_set(f)
    ee.taa_render_samples = samples(t)
    part = path + ".part.png"
    scene.render.filepath = part
    bpy.ops.render.render(write_still=True)
    os.replace(part, path)


if debug == "keys":
    # The proof of the key mapping: the keyboard from straight above, the
    # pressed letters' legends flared, every other key as it is.
    for letter, (objs, flare, c, fd) in pressed.items():
        flare.node.id_data.animation_data_clear()
        # Yellow, so they read apart from the rest (all white at full).
        flare.node.inputs["Emission Color"].default_value = (1.0, 0.45, 0.0, 1)
        base = flare.node.inputs["Base Color"]
        for link in list(base.links):
            flare.node.id_data.links.remove(link)
        base.default_value = (0, 0, 0, 1)
        flare.default_value = 1.2
    cam.animation_data_clear()
    target.animation_data_clear()
    cd.animation_data_clear()
    cam.constraints.clear()
    cd.type = "ORTHO"
    cd.ortho_scale = 0.30
    cd.dof.use_dof = False
    # Close, with a short depth range: the legends stand a few hundredths
    # of a millimetre proud of the keys' dishes, lost at a long range.
    cam.location = (0, 0.03, 0.06)
    cd.clip_start, cd.clip_end = 0.03, 0.08
    cam.rotation_euler = (0, 0, 0)
    scene.animation_data_clear()
    scene.view_settings.exposure = 0
    scene.frame_set(int(settle * fps) + 30)
    scene.render.filepath = os.path.join(out_dir, "keys-proof.png")
    bpy.ops.render.render(write_still=True)
elif debug == "side":
    pivot.animation_data_clear()
    pivot.rotation_euler = (OPEN_ANGLE * float(opt.get("shut", "1")), 0, 0)
    cam.animation_data_clear()
    target.animation_data_clear()
    cd.animation_data_clear()
    cam.location = (0.9, 0.06, 0.004)
    target.location = (0, 0.06, 0.004)
    cd.lens = float(opt.get("lens", "200"))
    cd.dof.use_dof = False
    scene.render.filepath = os.path.join(out_dir, f"side-{opt.get('shut', '1')}.png")
    bpy.ops.render.render(write_still=True)
elif "range" in opt:
    # range=a-b: those frames alone, timed.
    a, b = (int(x) for x in opt["range"].split("-"))
    t0 = time.time()
    for f in range(a, b + 1):
        render(f, os.path.join(out_dir, f"{f:04d}.png"))
    el = time.time() - t0
    print(f"macbook.py: frames {a}-{b} in {el:.1f} s, {el / (b - a + 1):.2f} s a frame", flush=True)
elif stills:
    for s in stills:
        t0 = time.time()
        render(1 + int(round(s * fps)), os.path.join(out_dir, f"still-{s:05.2f}.png"))
        print(f"macbook.py: still at {s:.2f} s in {time.time() - t0:.1f} s", flush=True)
else:
    # Frames already rendered are kept (tools/launch.sh clears the folder
    # when the timeline changes, or with FORCE=1); a frame is written whole
    # or not at all.
    t0, done = time.time(), 0
    for f in range(1, last + 1, step):
        path = os.path.join(out_dir, f"{f:04d}.png")
        if os.path.exists(path):
            continue
        render(f, path)
        done += 1
        if done % 30 == 0:
            print(f"macbook.py: frame {f}/{last}, {(time.time() - t0) / done:.2f} s a frame", flush=True)
