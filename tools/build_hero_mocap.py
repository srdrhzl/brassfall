"""Build the private Brassfall ranger from the locally licensed rifle starter pack.

Run with Blender 4.3+ in background mode:

    blender --background --python tools/build_hero_mocap.py -- \
        --source /path/to/FBX_Rifle_Starter_27A2 \
        --output game/art/hero_mocap.glb
"""

import argparse
import math
from pathlib import Path
from statistics import median
import sys
from tempfile import TemporaryDirectory

import bpy
from mathutils import Matrix, Vector
import numpy as np


CLIPS = {
    "walk": "W2_Walk_Aim_F_Loop_IPC.fbx",
    "jog": "W2_Jog_Aim_F_Loop_IPC.fbx",
    "idle": "W2_Stand_Aim_Idle_v2_IPC.fbx",
    "fire": "W2_Stand_Fire_Single_IPC.fbx",
}


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="Extracted rifle starter pack")
    parser.add_argument("--output", type=Path, required=True, help="Destination GLB path")
    return parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])


def import_fbx(path, animate):
    if not path.is_file():
        raise FileNotFoundError(path)
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.fbx(filepath=str(path), use_anim=animate, ignore_leaf_bones=True)
    return [obj for obj in bpy.context.scene.objects if obj not in before]


def load_animations(source):
    actions = {}
    original_rig = None
    body = None
    for name, filename in CLIPS.items():
        objects = import_fbx(source / "Animation" / "In-Place" / filename, True)
        rig = next(obj for obj in objects if obj.type == "ARMATURE")
        action = rig.animation_data.action
        action.name = name
        action.use_fake_user = True
        actions[name] = action
        if original_rig is None:
            original_rig = rig
            body = next(obj for obj in objects if obj.type == "MESH")
        else:
            if list(rig.data.bones.keys()) != list(original_rig.data.bones.keys()):
                raise ValueError(f"{filename} uses a different skeleton")
            for obj in objects:
                bpy.data.objects.remove(obj, do_unlink=True)
    original_rig.name = "RangerSkeleton"
    body.name = "RangerUniform"
    bpy.context.scene.render.fps = 30
    return original_rig, body, actions


def linear_rgb(rgb):
    def linear(value):
        value /= 255
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4
    return (*(linear(channel) for channel in rgb), 1.0)


def material(name, color, roughness=0.85, metallic=0.0):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    result.diffuse_color = linear_rgb(color)
    shader.inputs["Base Color"].default_value = result.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return result


def load_image(path, name, size):
    image = bpy.data.images.load(str(path), check_existing=False)
    image.name = name
    if max(image.size) > size:
        ratio = size / max(image.size)
        image.scale(round(image.size[0] * ratio), round(image.size[1] * ratio))
    return image


def use_texture(mat, image, tint=False):
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    color = texture.outputs["Color"]
    if tint:
        multiply = nodes.new("ShaderNodeMix")
        multiply.data_type = "RGBA"
        multiply.blend_type = "MULTIPLY"
        inputs = {socket.identifier: socket for socket in multiply.inputs}
        inputs["Factor_Float"].default_value = 1
        inputs["B_Color"].default_value = mat.diffuse_color
        links.new(color, inputs["A_Color"])
        color = next(socket for socket in multiply.outputs if socket.identifier == "Result_Color")
    links.new(color, nodes["Principled BSDF"].inputs["Base Color"])


def color_uniform(body, image, cache):
    # Shared fabric grain plus per-material base color keeps the palette
    # consistent on renderers with different vertex color import behavior.
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape((height, width, 4))
    detail = 0.73 + np.max(pixels[:, :, :3], axis=2) * 0.27
    pixels[:, :, :3] = detail[:, :, None]
    pixels[:, :, 3] = 1
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = str(cache / "fabric.jpg")
    image.file_format = "JPEG"
    image.save()
    image.pack()

    mesh = body.data
    mesh.materials.clear()
    for name, rgb in (
        ("Ochre parka", (249, 129, 47)),
        ("Olive hood", (86, 92, 75)),
        ("Dusty trousers", (118, 108, 91)),
        ("Weathered boots", (83, 76, 65)),
        ("Field gloves", (90, 83, 73)),
    ):
        cloth = material(name, rgb)
        use_texture(cloth, image, tint=True)
        mesh.materials.append(cloth)

    for face in mesh.polygons:
        center = body.matrix_world @ face.center
        if center.z > 1.56 and abs(center.x) < 0.23:
            face.material_index = 1
        elif abs(center.x) > 0.76:
            face.material_index = 4
        elif center.z >= 0.93:
            face.material_index = 0
        elif center.z >= 0.20:
            face.material_index = 2
        else:
            face.material_index = 3
        face.use_smooth = True


def attach_to_bone(obj, rig, bone, world_transform):
    obj.parent = rig
    obj.parent_type = "BONE"
    obj.parent_bone = bone
    bpy.context.view_layer.update()
    obj.matrix_world = world_transform
    bpy.context.view_layer.update()


def gear_box(rig, name, position, size, bevel, surface):
    bpy.ops.mesh.primitive_cube_add(size=1, location=position)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = obj.modifiers.new("Rounded fabric seams", "BEVEL")
    modifier.width = bevel
    modifier.segments = 2
    normal = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    normal.keep_sharp = True
    obj.data.materials.append(surface)
    attach_to_bone(obj, rig, "Spine2", obj.matrix_world.copy())


def add_field_pack(rig):
    olive = material("Olive canvas", (104, 105, 71))
    fabric = material("Faded canvas", (142, 134, 96))
    strap = material("Pack webbing", (75, 72, 56))
    metal = material("Weathered buckles", (162, 136, 86), 0.55, 0.65)
    for name, center, size, bevel, surface in (
        ("Ruck frame", (0, 0.202, 1.33), (0.296, 0.127, 0.34), 0.035, olive),
        ("Pack lid", (0, 0.224, 1.475), (0.303, 0.121, 0.099), 0.023, fabric),
        ("Utility pouch", (0, 0.270, 1.265), (0.198, 0.063, 0.122), 0.022, fabric),
        ("Left lashing", (0.102, 0.293, 1.397), (0.022, 0.011, 0.179), 0.004, strap),
        ("Right lashing", (-0.102, 0.293, 1.397), (0.022, 0.011, 0.179), 0.004, strap),
        ("Left buckle", (0.102, 0.299, 1.363), (0.032, 0.018, 0.024), 0.004, metal),
        ("Right buckle", (-0.102, 0.299, 1.363), (0.032, 0.018, 0.024), 0.004, metal),
    ):
        gear_box(rig, name, center, size, bevel, surface)


def empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    return obj


def mount_rifle(source, rig):
    rifle_mesh = next(obj for obj in import_fbx(source / "M4" / "M4_Rifle_01.fbx", False)
                      if obj.type == "MESH")
    rifle_mesh.name = "RifleMesh"
    receiver = material("Dark receiver", (92, 89, 83), 0.72, 0.28)
    diffuse = load_image(source / "M4" / "M4_Rifle_01.fbm" / "M4DF2048.jpg",
                         "Receiver detail", 768)
    use_texture(receiver, diffuse)
    rifle_mesh.data.materials.clear()
    rifle_mesh.data.materials.append(receiver)

    mount = empty("WeaponMount")
    forward = Vector((0.034, -1.0, 0.012)).normalized()
    right = forward.cross(Vector((0, 0, 1))).normalized()
    up = right.cross(forward)
    pose_transform = Matrix((right, forward, up)).transposed().to_4x4()
    pose_transform.translation = (-0.161, -0.177, 1.365)
    attach_to_bone(mount, rig, "RightHandMiddle1", pose_transform)

    rifle = empty("Rifle", mount)
    rifle_mesh.parent = rifle
    rifle_mesh.matrix_parent_inverse = Matrix.Identity(4)
    # Source mesh coordinates are X-right, Y-up, Z-forward in centimeters.
    rifle_mesh.matrix_basis = Matrix((
        (-0.01, 0, 0, 0),
        (0, 0, 0.01, 0),
        (0, 0.01, 0, -0.016),
        (0, 0, 0, 1),
    ))
    muzzle = empty("Muzzle", mount)
    muzzle.location = (0.0, 0.629, 0.086)
    return mount


def sample_floor(rig, body, clips):
    scene = bpy.context.scene
    minimums = []
    for name in ("idle", "walk"):
        action = clips[name]
        rig.animation_data.action = action
        first, last = (int(frame) for frame in action.frame_range)
        for frame in range(first, last + 1, 3):
            scene.frame_set(frame)
            depsgraph = bpy.context.evaluated_depsgraph_get()
            posed = body.evaluated_get(depsgraph)
            minimums.append(min((posed.matrix_world @ v.co).z for v in posed.data.vertices))
    return median(minimums)


def prepare_export(rig, clips):
    rig.animation_data.action = None
    for name, action in clips.items():
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.name = name
        track.mute = True


def main():
    args = arguments()
    source = args.source.expanduser().resolve()
    output = args.output.expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    with TemporaryDirectory(prefix="brassfall-mocap-") as cache:
        rig, body, clips = load_animations(source)
        scene = bpy.context.scene
        rig.data.pose_position = "REST"
        bpy.context.view_layer.update()
        albedo = load_image(source / "MotusMan" / "MotusMan_v55.fbm" / "MCG_diff.jpg",
                            "Woven fabric detail", 1024)
        color_uniform(body, albedo, Path(cache))
        add_field_pack(rig)
        rig.data.pose_position = "POSE"
        floor = sample_floor(rig, body, clips)
        rig.animation_data.action = clips["idle"]
        scene.frame_set(15)
        mount_rifle(source, rig)
        parent = empty("BrassfallRanger")
        rig.parent = parent
        # Blender scene forward becomes Godot -Z through the glTF Y-up conversion.
        parent.rotation_euler.z = math.pi
        parent.location.z = -floor
        prepare_export(rig, clips)
        bpy.context.view_layer.update()
        bpy.ops.export_scene.gltf(
            filepath=str(output),
            export_format="GLB",
            export_vertex_color="NONE",
            export_image_format="JPEG",
            export_jpeg_quality=88,
            export_animations=True,
            export_animation_mode="NLA_TRACKS",
            export_optimize_animation_size=True,
        )
        print(f"Exported {output} with floor correction {-floor:.4f} m")
        for name, action in clips.items():
            print(f"{name}: {(action.frame_range[1] - action.frame_range[0]) / 30:.3f}s")


if __name__ == "__main__":
    main()
