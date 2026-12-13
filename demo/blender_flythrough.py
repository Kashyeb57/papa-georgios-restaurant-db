"""Papa Georgios restaurant — procedural Blender flythrough (optional Plan B).

Builds a simple dollhouse restaurant (floor, kitchen counter, ovens, sushi
bar, 6 tables) and animates an orbiting camera. Render headless:

  blender -b --python demo/blender_flythrough.py -- --render out_prefix

Without `--render` it just builds the scene and saves flythrough.blend.
No assets/accounts needed. Requires Blender 4.3+ (Eevee).
Enable: blender -b --python demo/blender_flythrough.py
"""
import math
import os
import sys

import bpy

# --- clean slate -----------------------------------------------------------
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
    for item in list(coll):
        coll.remove(item)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--render" in argv


def mat(name, rgb, rough=0.85, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


WOOD = mat("Wood", (0.42, 0.29, 0.17))
DARK_WOOD = mat("DarkWood", (0.30, 0.20, 0.12))
COUNTER = mat("Counter", (0.62, 0.52, 0.38))
STEEL = mat("Steel", (0.25, 0.25, 0.26), 0.4, 0.7)
OVEN_GLOW = mat("OvenGlow", (1.0, 0.35, 0.08))
SUSHI = mat("SushiBar", (0.10, 0.20, 0.22))
PIZZA = mat("Pizza", (0.85, 0.62, 0.22), 0.7)
WALL = mat("Wall", (0.45, 0.33, 0.22))


def box(name, loc, scale, material):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(material)
    return ob


def cylinder(name, loc, radius, depth, material):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(material)
    return ob


# --- room ------------------------------------------------------------------
box("Floor", (0, 0, -0.1), (8, 5.5, 0.1), DARK_WOOD)
box("BackWall", (0, -5.5, 1.3), (8, 0.12, 1.3), WALL)
box("LeftWall", (-8, 0, 1.3), (0.12, 5.5, 1.3), WALL)

# kitchen counter + ovens (back)
box("KitchenCounter", (-3.5, -4.4, 0.5), (3.5, 0.6, 0.5), COUNTER)
for i in range(3):
    x = -6 + i * 2.2
    box(f"Oven{i}", (x, -4.9, 0.7), (0.8, 0.5, 0.7), STEEL)
    box(f"OvenGlow{i}", (x, -4.38, 0.7), (0.65, 0.05, 0.45), OVEN_GLOW)
# sushi bar (back right)
box("SushiBar", (5.2, -4.4, 0.5), (2.25, 0.55, 0.5), SUSHI)
box("SushiTop", (5.2, -4.4, 1.05), (2.25, 0.65, 0.06), mat("Marble", (0.85, 0.9, 0.89), 0.3))

# tables 1..6 with chairs + pizza
for i in range(6):
    tx = -5.5 + (i % 3) * 4.2
    ty = 0.8 + (i // 3) * 3.4
    box(f"Table{i+1}", (tx, ty, 0.85), (1.0, 0.7, 0.06), WOOD)
    for dx, dy in ((-0.6, -1.15), (0.6, -1.15), (-0.6, 1.15), (0.6, 1.15)):
        box(f"Chair{i+1}", (tx + dx, ty + dy, 0.25), (0.28, 0.28, 0.25), DARK_WOOD)
    cylinder(f"Pizza{i+1}", (tx, ty, 0.95), 0.42, 0.05, PIZZA)

# --- lights + camera path ---------------------------------------------------
bpy.ops.object.light_add(type="SUN", location=(8, 6, 14))
sun = bpy.context.active_object
sun.data.energy = 3
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
bpy.ops.object.light_add(type="POINT", location=(-5, -3, 4))
bpy.context.active_object.data.energy = 800

cam_data = bpy.data.cameras.new("FlyCam")
cam = bpy.data.objects.new("FlyCam", cam_data)
bpy.context.collection.objects.link(cam)
bpy.context.scene.camera = cam
target = bpy.data.objects.new("CamTarget", None)
bpy.context.collection.objects.link(target)
target.location = (0, -0.5, 0.8)
con = cam.constraints.new("TRACK_TO")
con.target = target
con.track_axis = "TRACK_NEGATIVE_Z"
con.up_axis = "UP_Y"

FRAMES = 150
for f in range(1, FRAMES + 1):
    t = (f - 1) / (FRAMES - 1)
    ang = math.radians(-35 + 110 * t)          # sweep across the room
    r = 13 - 3 * math.sin(math.pi * t)         # gentle push-in
    cam.location = (r * math.sin(ang), r * math.cos(ang) * 0.9 + 2, 9 - 3.5 * t)
    cam.keyframe_insert("location", frame=f)

scene = bpy.context.scene
scene.frame_start, scene.frame_end = 1, FRAMES
scene.render.fps = 30
scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
# Env override for slow/headless machines (Intel iGPU): PG_FAST=1 renders 640x360 at 50% scale.
if os.environ.get("PG_FAST"):
    scene.render.resolution_percentage = 50

blend_path = os.path.abspath("flythrough.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)
print(f"Saved scene -> {blend_path}")

if RENDER:
    prefix = argv[argv.index("--render") + 1] if len(argv) > 1 else "flythrough/frame_"
    # Blender resolves relative render paths against the .blend location, not cwd — force absolute.
    prefix = os.path.abspath(prefix)
    os.makedirs(os.path.dirname(prefix), exist_ok=True)
    scene.render.filepath = prefix
    scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(animation=True)
    print(f"Rendered frames -> {prefix}####")
    print(f"Frame count check: {len([f for f in os.listdir(os.path.dirname(prefix)) if f.startswith('frame_')])}")
print("Done. Tip: encode with  ffmpeg -framerate 30 -i frame_%04d.png -c:v libx264 flythrough.mp4")
