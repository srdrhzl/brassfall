"""Build private Brassfall infected models from the extracted Zombie Starter pack.

    blender --background --python tools/build_zombie_mocap.py -- \
        --source /path/to/FBX_Zombie_27_Starter --output-dir game/art
"""

import argparse
from functools import partial
import math
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
from build_hero_mocap import (
    attach_to_bone, empty, import_fbx, load_image, material, prepare_export,
    sample_floor, use_texture,
)


CLIPS = {
    "idle": "Zombie_Idle_1_v2_IPC.fbx",
    "walk": "Zombie_Walk_F_1_Loop_IPC.fbx",
    "chase": "Zombie_Chase_1_Loop_IPC.fbx",
    "sprint": "Zombie_HyperChase_1_Loop_IPC.fbx",
    "melee": "Zombie_Atk_Arms_3_SHORT_Loop_IPC.fbx",
    "crawl": "Zombie_Crawl_1_Loop_IPC.fbx",
    "walk_to_crawl": "Zombie_Stand to_Crawl_1_IPC.fbx",
    "death_back": "Zombie_Death_Back_Mid_1_IPC.fbx",
    "death_hit_back": "Zombie_Death_Hit_Back_1_IPC.fbx",
}
LEG_SEAM = 0.457
ARM_SEAM = 0.521
NECK_SEAM = 1.594
NECK_HALF_WIDTH = 0.144

OUTFITS = {
    "zombie": {
        "coat": (103, 99, 69), "pants": (105, 82, 58),
        "shoes": (73, 61, 48), "skin": (151, 130, 109),
        "rust": (82, 54, 42), "bone": (140, 120, 97),
    },
    "officer": {
        "coat": (76, 82, 81), "pants": (72, 70, 61),
        "shoes": (65, 59, 50), "skin": (127, 110, 93),
        "rust": (74, 48, 40), "bone": (134, 112, 89),
    },
}


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="Extracted Zombie Starter pack")
    parser.add_argument("--output-dir", type=Path, required=True, help="Private GLB output directory")
    return parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])


def load_mocap(source):
    pool = {}
    primary = None
    body = None
    for name, filename in CLIPS.items():
        objects = import_fbx(source / "Animation" / "In_Place" / filename, True)
        armature = next(obj for obj in objects if obj.type == "ARMATURE")
        action = armature.animation_data.action
        action.name = name
        action.use_fake_user = True
        pool[name] = action
        if primary is None:
            primary = armature
            body = next(obj for obj in objects if obj.type == "MESH")
        else:
            if list(armature.data.bones.keys()) != list(primary.data.bones.keys()):
                raise ValueError(f"The source skeleton of {filename} differs from the base.")
            for obj in objects:
                bpy.data.objects.remove(obj, do_unlink=True)

    # Cut the licensed crawl's strongest right-arm reach into a short prone strike.
    attack = pool["crawl"].copy()
    attack.name = "crawl_melee"
    attack.use_fake_user = True
    first, end = 39, 72
    for curve in attack.fcurves:
        values = [(frame - first + 1, curve.evaluate(frame)) for frame in range(first, end + 1)]
        curve.keyframe_points.clear()
        curve.keyframe_points.add(len(values))
        curve.keyframe_points.foreach_set("co", [value for point in values for value in point])
        for key in curve.keyframe_points:
            key.interpolation = "LINEAR"
        curve.update()
    pool["crawl_melee"] = attack
    primary.name = "InfectedSkeleton"
    bpy.context.scene.render.fps = 30
    return primary, body, pool


def fabric_source(source, cache):
    image = load_image(
        source / "MotusMan_v55" / "MotusMan_v55.fbm" / "MCG_diff.jpg",
        "Weathered fabric", 768,
    )
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape((height, width, 4))
    y, x = np.indices((height, width), dtype=np.float32)
    grime = np.sin(x * 0.033 + 1.6 * np.sin(y * 0.038)) * np.cos(y * 0.027)
    detail = np.clip(0.76 + 0.21 * np.max(pixels[:, :, :3], axis=2) + 0.06 * grime, 0, 1)
    pixels[:, :, :3] = detail[:, :, None]
    pixels[:, :, 3] = 1
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = str(cache / "infected_fabric.jpg")
    image.file_format = "JPEG"
    image.save()
    image.pack()
    return image


def add_uniform_materials(body, palette, image, role):
    body.data.materials.clear()
    tones = {}
    for index, (name, rgb) in enumerate(palette.items()):
        surface = material(f"{role.title()} {name}", rgb)
        if name not in ("skin", "bone"):
            use_texture(surface, image, tint=True)
        body.data.materials.append(surface)
        tones[name] = index

    for face in body.data.polygons:
        x, y, z = body.matrix_world @ face.center
        if (abs(x) > (0.54 if role == "zombie" else 0.70)) or (z > 1.53 and abs(x) < 0.08):
            band = "skin"
        elif z >= 0.97:
            band = "coat"
        elif z >= 0.175:
            band = "pants"
        else:
            band = "shoes"
        shoulder_grime = ((x + 0.12) / 0.094) ** 2 + ((z - 1.25) / 0.16) ** 2
        knee_grime = ((x - 0.156) / 0.093) ** 2 + ((z - 0.54) / 0.11) ** 2
        if y < 0.025 and min(shoulder_grime, knee_grime) < (0.55 + 0.1 * math.sin(z * 148)):
            band = "rust"
        face.material_index = tones[band]
        face.use_smooth = True
    return tones


def cut_body(body, tones):
    """Separate the distal limbs and cap the exposed neck on the original skin."""
    transform = body.matrix_world.copy()
    inverse = transform.inverted()
    slices = [
        (Vector((0, 0, LEG_SEAM)), Vector((0, 0, 1))),
        (Vector((ARM_SEAM, 0, 0)), Vector((1, 0, 0))),
        (Vector((-ARM_SEAM, 0, 0)), Vector((1, 0, 0))),
        (Vector((0, 0, NECK_SEAM)), Vector((0, 0, 1))),
    ]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    for point, normal in slices:
        bmesh.ops.bisect_plane(
            bm, geom=[*bm.verts, *bm.edges, *bm.faces], dist=0.0002,
            plane_co=inverse @ point, plane_no=(transform.to_3x3().transposed() @ normal).normalized(),
        )

    def zone(face):
        x, _y, z = transform @ face.calc_center_median()
        if x > ARM_SEAM:
            return "LowerLeftArm"
        if x < -ARM_SEAM:
            return "LowerRightArm"
        if z < LEG_SEAM:
            return "LowerLeftLeg" if x > 0 else "LowerRightLeg"
        if z > NECK_SEAM and abs(x) < NECK_HALF_WIDTH:
            return "RemoveHelmet"
        return "InfectedBody"

    def extract(name, keep, cap=None):
        piece = bm.copy()
        remove_faces = [face for face in piece.faces if not keep(face)]
        bmesh.ops.delete(piece, geom=remove_faces, context="FACES_ONLY")
        if cap:
            point, normal, side = cap

            def at_cut(vert):
                position = transform @ vert.co
                if name == "NeckStump" and abs(position.x) > NECK_HALF_WIDTH:
                    return False
                return abs((position - point).dot(normal)) < 0.00015

            seam_edges = [
                edge for edge in piece.edges
                if edge.is_boundary and all(at_cut(vert) for vert in edge.verts)
                and (side == 0 or side * (transform @ edge.verts[0].co).x > 0)
            ]
            added = set(bmesh.ops.holes_fill(piece, edges=seam_edges, sides=0)["faces"])
            if not added:
                raise RuntimeError(f"Unable to form a closed skinned cut for {name}")
            bmesh.ops.delete(piece, geom=[face for face in piece.faces if face not in added], context="FACES_ONLY")
            for face in piece.faces:
                face.material_index = tones["rust" if name == "NeckStump" or len(face.verts) < 4 else "bone"]
                face.smooth = False
        bmesh.ops.delete(piece, geom=[vert for vert in piece.verts if not vert.link_faces], context="VERTS")
        bmesh.ops.recalc_face_normals(piece, faces=list(piece.faces))
        output = body.copy()
        output.name = name
        output.data = body.data.copy()
        output.data.name = name
        bpy.context.collection.objects.link(output)
        piece.to_mesh(output.data)
        if not output.data.polygons:
            raise RuntimeError(f"No polygons in {name}")
        print(f"Mesh {name}: {len(output.data.polygons)} polygons")
        piece.free()

    def in_zone(name, face):
        return zone(face) == name

    upper = partial(in_zone, "InfectedBody")
    extract("InfectedBody", upper)
    for name in ("LowerLeftLeg", "LowerRightLeg", "LowerLeftArm", "LowerRightArm"):
        extract(name, partial(in_zone, name))
    extract("LeftStump", upper, (*slices[0], 1))
    extract("RightStump", upper, (*slices[0], -1))
    extract("LeftArmStump", upper, (*slices[1], 0))
    extract("RightArmStump", upper, (*slices[2], 0))
    extract("NeckStump", upper, (*slices[3], 0))
    bpy.data.objects.remove(body, do_unlink=True)
    bm.free()


def parent_in_rest(obj, parent):
    bpy.context.view_layer.update()
    world = obj.matrix_world.copy()
    obj.parent = parent
    bpy.context.view_layer.update()
    obj.matrix_world = world
    bpy.context.view_layer.update()


def attached_mesh(parent, name, verts, faces, surface):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(surface)
    for face in mesh.polygons:
        face.use_smooth = True
    parent_in_rest(obj, parent)
    return obj


def shell(parent, name, rings, surface, sculpt=False):
    verts, faces = [], []
    sides = 32
    for level, (z, width, depth, center_y) in enumerate(rings):
        for section in range(sides):
            angle = section * math.tau / sides
            x = width * math.sin(angle)
            forwardness = math.cos(angle)
            y = center_y - depth * forwardness
            if sculpt and forwardness > 0:
                socket = 0.020 * math.exp(-((abs(x) - 0.034) / 0.02) ** 2 - ((z - 1.718) / 0.021) ** 2)
                cheek = 0.012 * math.exp(-((abs(x) - 0.057) / 0.017) ** 2 - ((z - 1.686) / 0.025) ** 2)
                y += socket - cheek
                x += 0.004 * math.sin(z * 42)
            verts.append((x, y, z))
            if level:
                index = level * sides
                following = (section + 1) % sides
                faces.append((index-sides+section, index-sides+following,
                              index+following, index+section))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range(len(verts) - sides, len(verts))))
    return attached_mesh(parent, name, verts, faces, surface)


def ellipsoid(parent, name, center, radii, surface):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = radii
    bpy.context.view_layer.update()
    obj.data.materials.append(surface)
    for face in obj.data.polygons:
        face.use_smooth = True
    parent_in_rest(obj, parent)
    return obj


def add_head_pivot(rig, actions):
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    world_to_rig = rig.matrix_world.inverted()
    bpy.ops.object.mode_set(mode="EDIT")
    joint = rig.data.edit_bones.new("HeadPivot")
    joint.parent = rig.data.edit_bones["Neck"]
    joint.head = world_to_rig @ Vector((0, 0.058, NECK_SEAM))
    joint.tail = world_to_rig @ Vector((0, 0.058, NECK_SEAM + 0.075))
    joint.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    pivot = rig.pose.bones["HeadPivot"]
    pivot.rotation_mode = "QUATERNION"
    rest = rig.matrix_world @ pivot.bone.matrix_local
    x_axis = rest.to_3x3().normalized().inverted() @ Vector((1, 0, 0))
    for name, clip in actions.items():
        rig.animation_data.action = clip
        first, last = (int(frame) for frame in clip.frame_range)
        if name == "walk_to_crawl":
            keys = ((first, 0), (first + 25, 0), (first + 53, -22), (last, -22))
        else:
            pitch = -22 if name in ("crawl", "crawl_melee") else 0
            keys = ((first, pitch), (last, pitch))
        for frame, pitch in keys:
            pivot.rotation_quaternion = Quaternion(x_axis, math.radians(pitch))
            pivot.keyframe_insert(data_path="rotation_quaternion", frame=frame, group="HeadPivot")


def add_head(rig, role, palette):
    # The pivot follows the vendor Neck. Its meter-scale child frame gives
    # Godot anatomical forward for hit markers and a detached head visual.
    anchor = empty("HeadParts")
    frame = Matrix.Rotation(math.pi, 4, "Z")
    frame.translation = (0, 0.058, NECK_SEAM)
    attach_to_bone(anchor, rig, "HeadPivot", frame)
    inverse = frame.inverted()
    officer = role == "officer"
    center = Vector((0, 0.053, 1.735 if officer else 1.721))
    for name, position in (
        ("HeadCenter", center),
        ("HeadFace", Vector((0, -0.057, center.z))),
    ):
        marker = empty(name, anchor)
        marker.location = inverse @ position

    skin = material("Weathered flesh", palette["skin"], 0.96)
    sockets = material("Shadowed sockets", (59, 48, 43))
    eyes = material("Clouded eyes", (145, 141, 119))
    mouth = material("Shadowed mouth", (52, 38, 34))
    head = [
        (1.568, .055, .068, .064), (1.585, .057, .075, .055),
        (1.617, .058, .101, .044), (1.645, .063, .112, .052),
        (1.674, .075, .111, .048), (1.706, .080, .106, .047),
        (1.736, .081, .106, .049), (1.764, .079, .106, .052),
        (1.791, .069, .089, .060), (1.812, .044, .064, .064),
        (1.821, .012, .016, .064),
    ]
    shell(anchor, "InfectedHead", head, skin, sculpt=True)
    for sign, side in ((-1, "R"), (1, "L")):
        ellipsoid(anchor, f"Socket{side}", (sign * .033, -.049, 1.715),
                  (.022, .011, .010), sockets)
        ellipsoid(anchor, f"Eye{side}", (sign * .033, -.059, 1.715),
                  (.010, .005, .0046), eyes)
    ellipsoid(anchor, "NasalBridge", (0, -.065, 1.701), (.014, .025, .024), skin)
    ellipsoid(anchor, "MouthShadow", (0, -.062, 1.650), (.027, .006, .010), mouth)

    if role == "officer":
        helmet = material("Scuffed helmet shell", (75, 74, 63))
        shell(anchor, "FieldHelmet", [
            (1.715, .090, .108, .073), (1.750, .097, .122, .070),
            (1.793, .090, .111, .067), (1.827, .073, .086, .064),
            (1.848, .050, .065, .066), (1.854, .012, .024, .069),
        ], helmet)
    else:
        hair = material("Uneven scalp", (77, 67, 53))
        shell(anchor, "Scalp", [
            (1.771, .079, .106, .055), (1.797, .069, .093, .060),
            (1.817, .043, .070, .065), (1.826, .011, .020, .068),
        ], hair)


def rounded_armor(rig, name, center, scale, surface):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bevel = obj.modifiers.new("Rounded bag corners", "BEVEL")
    bevel.width = 0.012
    bevel.segments = 2
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    obj.data.materials.append(surface)
    attach_to_bone(obj, rig, "Spine2", obj.matrix_world.copy())


def add_officer_armor(rig):
    canvas = material("Dusty ballistic canvas", (89, 83, 64))
    pouch = material("Worn pouch fabric", (113, 103, 83))
    shoulder = material("Shoulder webbing", (101, 96, 77))
    rounded_armor(rig, "Chest carrier", (0, -.052, 1.330), (.28, .071, .20), canvas)
    rounded_armor(rig, "Back carrier", (0, .175, 1.355), (.273, .078, .224), canvas)
    for x in (-.083, 0, .083):
        rounded_armor(rig, "Carrier pouch", (x, -.100, 1.260), (.067, .060, .089), pouch)
    for sign in (-1, 1):
        rounded_armor(rig, "Shoulder pad", (sign*.145, .036, 1.475), (.083, .171, .038), shoulder)


def build(source, output, role, cache):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rig, body, actions = load_mocap(source)
    floor = sample_floor(rig, body, actions)
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    palette = OUTFITS[role]
    fabric = fabric_source(source, cache)
    tones = add_uniform_materials(body, palette, fabric, role)
    cut_body(body, tones)
    add_head_pivot(rig, actions)
    add_head(rig, role, palette)
    if role == "officer":
        add_officer_armor(rig)
    rig.data.pose_position = "POSE"
    parent = empty("InfectedOfficer" if role == "officer" else "InfectedWalker")
    rig.parent = parent
    parent.rotation_euler.z = math.pi
    parent.location.z = -floor
    prepare_export(rig, actions)
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(
        filepath=str(output), export_format="GLB", export_vertex_color="NONE",
        export_image_format="JPEG", export_jpeg_quality=86, export_animations=True,
        export_animation_mode="NLA_TRACKS", export_optimize_animation_size=True,
    )
    print(f"Exported {output} with floor correction {-floor:.4f} m")
    for name, action in actions.items():
        print(f"{name}: {(action.frame_range[1] - action.frame_range[0]) / 30:.3f}s")


def main():
    args = arguments()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="brassfall-zombie-") as cache:
        for role in OUTFITS:
            build(args.source.resolve(), args.output_dir.resolve() / f"{role}_mocap.glb", role, Path(cache))


if __name__ == "__main__":
    main()
