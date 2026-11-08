# Blender script (stage 11): puts a skeleton into a one-mesh animal (Tripo GLB)
# and exports a skinned FBX for Roblox.
#
# Run headless with the portable Blender:
#   blender.exe -b --factory-startup -P tools/blender/rig_quadruped.py -- <in.glb> <out.fbx> <report.json> [forward]
#   forward: auto (default), +X, -X, +Y or -Y = where the animal looks in Blender
#
# How it works (no AI, plain geometry):
#   - Z is up (Blender); the body lies along X or Y (the longer side); the
#     head end is the end where the highest 5 % of the vertices are (head and
#     ears), unless the forward direction is given (2026-11-09: assuming -X
#     made the pig walk backwards - its head was at +X)
#   - feet = the lowest vertices; they fall into 4 groups (front/back x left/right)
#     or 2 groups for birds -> one leg column each
#   - leg top = the height where the horizontal cross-section suddenly grows
#     (the legs end and the belly starts)
#   - head = the front part above the legs, tail = the very back
#   - bones: Root (on the ground) -> Body -> Head, Body -> Tail,
#     Root -> Leg<FB><Side>Upper -> Leg<FB><Side>Lower
#   - every vertex gets weights by where it is (leg / head / tail / body)
#     with soft blends at the joints, so the skin bends instead of tearing.

import bpy
import json
import math
import sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SOURCE, OUTPUT, REPORT = argv[0], argv[1], argv[2]

FORWARD_ARG = argv[3] if len(argv) > 3 else "auto"
UP = Vector((0, 0, 1))
TOP_SHARE = 0.05        # the highest 5 % of the vertices mark the head end

FOOT_SHARE = 0.06       # feet = lowest 6 % of the height
SLICE_SHARE = 0.02      # cross-section slices of 2 % of the height
GRID = 40               # cross-section grid cells per side
BODY_GROWTH = 3.0       # leg top = first slice 3x wider than the feet
HIP_INSIDE_SHARE = 0.08 # hip joint sits this far (of height) inside the body
HEAD_SHARE = 0.30       # front 30 % of the length is head
TAIL_TIP_SHARE = 0.04   # the last 4 % of the length (above the legs) is the tail tip
TAIL_RADIUS_SHARE = 0.10 # skin within 10 % of the length from the tail tip follows the tail
BLEND_SHARE = 0.05      # soft weight blend zones (of length / height)
LEG_RADIUS_FACTOR = 1.6 # vertices this many leg radii from a leg column belong to the leg

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)

# One mesh object, transforms applied, nothing else in the scene.
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
if len(meshes) > 1:
    bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
    if o != obj:
        bpy.data.objects.remove(o, do_unlink=True)
obj.name = "Body"

verts = [v.co.copy() for v in obj.data.vertices]

# Which way does the animal look? ------------------------------------------------------
AXES = {"+X": Vector((1, 0, 0)), "-X": Vector((-1, 0, 0)), "+Y": Vector((0, 1, 0)), "-Y": Vector((0, -1, 0))}
if FORWARD_ARG in AXES:
    FORWARD = AXES[FORWARD_ARG]
else:
    span_x = max(v.x for v in verts) - min(v.x for v in verts)
    span_y = max(v.y for v in verts) - min(v.y for v in verts)
    axis = Vector((1, 0, 0)) if span_x >= span_y else Vector((0, 1, 0))
    center = sum((v.dot(axis) for v in verts)) / len(verts)
    heights = sorted(v.z for v in verts)
    top = [v for v in verts if v.z >= heights[int(len(heights) * (1 - TOP_SHARE))]]
    top_center = sum(v.dot(axis) for v in top) / len(top)
    FORWARD = axis if top_center > center else -axis
SIDE = UP.cross(FORWARD)  # one side (which one is "left" is decided in Roblox)
print("FORWARD", tuple(FORWARD))

along = [v.dot(FORWARD) for v in verts]
side = [v.dot(SIDE) for v in verts]
height = [v.z for v in verts]
min_a, max_a = min(along), max(along)
min_b, max_b = min(side), max(side)
min_z, max_z = min(height), max(height)
L, W, H = max_a - min_a, max_b - min_b, max_z - min_z


def point(a, b, z):
    return FORWARD * a + SIDE * b + UP * z


# Feet -> leg columns ---------------------------------------------------------------
feet = [i for i in range(len(verts)) if height[i] < min_z + FOOT_SHARE * H]
feet_a = sum(along[i] for i in feet) / len(feet)
feet_b = sum(side[i] for i in feet) / len(feet)
spread_a = max(along[i] for i in feet) - min(along[i] for i in feet)
two_legged = spread_a < 0.25 * L
groups = {}
for i in feet:
    front = "Front" if along[i] > feet_a else "Back"
    key = ("" if two_legged else front) + ("A" if side[i] > feet_b else "B")
    groups.setdefault(key, []).append(i)
legs = {}
for key, members in groups.items():
    ca = sum(along[i] for i in members) / len(members)
    cb = sum(side[i] for i in members) / len(members)
    radius = max(math.hypot(along[i] - ca, side[i] - cb) for i in members)
    legs[key] = {"a": ca, "b": cb, "r": max(radius, 0.02 * L)}

# Leg top: where the cross-section suddenly grows ----------------------------------
def occupied(z0, z1):
    cells = set()
    for i in range(len(verts)):
        if z0 <= height[i] < z1:
            cells.add((int((along[i] - min_a) / L * GRID), int((side[i] - min_b) / W * GRID)))
    return len(cells)

step = SLICE_SHARE * H
base = max(1, (occupied(min_z, min_z + step) + occupied(min_z + step, min_z + 2 * step)) / 2)
leg_top = min_z + 0.35 * H
z = min_z + 2 * step
while z < min_z + 0.7 * H:
    if occupied(z, z + step) > BODY_GROWTH * base:
        leg_top = z
        break
    z += step
hip_z = leg_top + HIP_INSIDE_SHARE * H
knee_z = min_z + (leg_top - min_z) * 0.5

# Head, tail, body -------------------------------------------------------------------
neck_a = max_a - HEAD_SHARE * L
head_idx = [i for i in range(len(verts)) if along[i] > neck_a and height[i] > leg_top]
head_c = sum((verts[i] for i in head_idx), Vector()) / max(1, len(head_idx))
tail_idx = [i for i in range(len(verts)) if along[i] < min_a + TAIL_TIP_SHARE * L and height[i] > leg_top]
tail_c = sum((verts[i] for i in tail_idx), Vector()) / max(1, len(tail_idx))
tail_radius = TAIL_RADIUS_SHARE * L
body_idx = [i for i in range(len(verts)) if along[i] <= neck_a and height[i] > leg_top]
body_c = sum((verts[i] for i in body_idx), Vector()) / max(1, len(body_idx))
neck_point = point(neck_a, body_c.dot(SIDE), head_c.z - 0.1 * H)
tail_base = tail_c + FORWARD * 0.06 * L

# Armature ---------------------------------------------------------------------------
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, head, tail, parent=None):
    b = arm_data.edit_bones.new(name)
    b.head, b.tail = head, tail
    if parent:
        b.parent = arm_data.edit_bones[parent]
    return name

ground_center = Vector((body_c.x, body_c.y, min_z))
bone("Root", ground_center, ground_center + UP * 0.1 * H)
bone("Spine", body_c, neck_point, "Root")
bone("Head", neck_point, head_c + FORWARD * 0.15 * L, "Spine")
bone("Tail", tail_base, tail_c - FORWARD * 0.05 * L, "Spine")
leg_bones = {}
for key, leg in legs.items():
    name = "Leg" + key
    upper = bone(name + "Upper", point(leg["a"], leg["b"], hip_z), point(leg["a"], leg["b"], knee_z), "Root")
    lower = bone(name + "Lower", point(leg["a"], leg["b"], knee_z), point(leg["a"], leg["b"], min_z + 0.01 * H), name + "Upper")
    leg_bones[key] = (upper, lower)
bpy.ops.object.mode_set(mode="OBJECT")

# Weights ----------------------------------------------------------------------------
groups_by_name = {name: obj.vertex_groups.new(name=name) for name in [b.name for b in arm_data.bones] if name != "Root"}


def smooth(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)

blend_l = BLEND_SHARE * L
blend_h = BLEND_SHARE * H
counts = {}
for i, v in enumerate(verts):
    weights = {}
    leg_key, leg_dist = None, None
    for key, leg in legs.items():
        d = math.hypot(along[i] - leg["a"], side[i] - leg["b"])
        if d < leg["r"] * LEG_RADIUS_FACTOR and (leg_dist is None or d < leg_dist):
            leg_key, leg_dist = key, d
    if leg_key and height[i] < hip_z:
        upper, lower = leg_bones[leg_key]
        leg_share = 1 - smooth(leg_top - blend_h, hip_z, height[i])   # 1 in the leg, 0 inside the body
        lower_share = 1 - smooth(knee_z - blend_h, knee_z + blend_h, height[i])
        weights[lower] = leg_share * lower_share
        weights[upper] = leg_share * (1 - lower_share)
        weights["Spine"] = 1 - leg_share
    else:
        head_share = smooth(neck_a - blend_l, neck_a + blend_l, along[i])
        tail_share = 1 - smooth(tail_radius * 0.5, tail_radius, (v - tail_c).length)
        weights["Head"] = head_share
        weights["Tail"] = tail_share
        weights["Spine"] = max(0.0, 1 - head_share - tail_share)
    for name, w in weights.items():
        if w > 0.001:
            groups_by_name[name].add([i], w, "REPLACE")
            counts[name] = counts.get(name, 0) + 1

obj.parent = arm
modifier = obj.modifiers.new("Armature", "ARMATURE")
modifier.object = arm

# Export -----------------------------------------------------------------------------
bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.fbx(
    filepath=OUTPUT,
    use_selection=True,
    object_types={"ARMATURE", "MESH"},
    add_leaf_bones=False,
    bake_anim=False,
    path_mode="COPY",
    embed_textures=True,
)

report = {
    "forward": list(FORWARD),
    "size": {"length": L, "width": W, "height": H},
    "two_legged": two_legged,
    "legs": legs,
    "leg_top": leg_top - min_z,
    "hip": hip_z - min_z,
    "knee": knee_z - min_z,
    "weighted_vertices": counts,
    "vertices": len(verts),
    "bones": [b.name for b in arm_data.bones],
}
with open(REPORT, "w") as f:
    json.dump(report, f, indent=2)
print("RIG REPORT", json.dumps(report))
