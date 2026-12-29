"""Blender 4.3: sample private clips in the same fighter-relative space.
Rows: pelvis translation, spine, shoulder axis, neck, hip axis, two arms
(upper/lower), two legs (upper/lower/toe/ankle), then five tail links.
The source skeleton and meshes never enter the Godot project.
"""
from pathlib import Path
import math
import sys
import json
import bpy
from mathutils import Vector

UP = Vector((0, 0, 1))
FPS = 60


def extract(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    roo = path.suffix == ".glb"
    pair = path.suffix == ".bvh"
    if roo:
        bpy.ops.import_scene.gltf(filepath=str(path))
    elif pair:
        bpy.ops.import_anim.bvh(filepath=str(path), axis_forward='-Z', axis_up='Y',
                                frame_start=0, use_fps_scale=False)
    else:
        bpy.ops.import_scene.fbx(filepath=str(path), use_anim=True, anim_offset=0.,
                                 use_image_search=False)
    arm = next(o for o in scene.objects if o.type == 'ARMATURE' and o.animation_data)
    data = arm.animation_data
    bones = {p.name.rsplit(':', 1)[-1].removeprefix('mixamorig_'): p for p in arm.pose.bones}
    if roo:
        for track in data.nla_tracks:
            track.mute = True
        for side, suffix in (('Left', '_l'), ('Right', '_r')):
            for dst, src in zip(('Arm','ForeArm','Hand','UpLeg','Leg','Foot','ToeBase'),
                                ('upperarm','forearm','hand','thigh','shin','foot','toe')):
                bones[side+dst] = bones[src+suffix]
        for name in ('Hips', 'Neck', 'Head'):
            bones[name] = bones[name.lower()]

    def bind(j):
        return arm.matrix_world @ bones[j].bone.head_local

    def point(j):
        return arm.matrix_world @ bones[j].head

    right = bind('RightUpLeg') - bind('LeftUpLeg')
    right.z = 0
    right.normalize()
    front = right.cross(UP)
    if front.dot(bind('RightToeBase') - bind('RightFoot')) < 0:
        front.negate()
    if pair:
        # The two actors face each other along the same laboratory axis.
        front = Vector((0, 1 if path.stem == '18_05' else -1, 0))
        right = front.cross(UP)
    scale = (.89 if roo else .85) / sum((bind(a)-bind(b)).length for a, b in
               [('RightUpLeg','RightLeg'), ('RightLeg','RightFoot')])

    def xyz(v):
        return Vector((front.dot(v), v.z, right.dot(v)))

    def unit(a, b):
        v = xyz(point(b) - point(a))
        if v.length < .000001:
            raise ValueError(f"{path}: degenerate {a}, {b}")
        return v.normalized()

    result = {}
    for action in (list(bpy.data.actions) if roo else [data.action]):
        data.action = action
        name = "Roo" + action.name.split('_KangarooRig')[0] if roo else path.stem
        first, last = action.frame_range
        hz = 120 if pair else scene.render.fps / scene.render.fps_base
        if pair:
            first += 1  # BVH rest sample
        frames = []
        for n in range(round((last - first) * FPS / hz) + 1):
            t = min(last, first + n * hz / FPS)
            scene.frame_set(math.floor(t), subframe=t-math.floor(t))
            root = xyz(point("Hips")) * scale
            if not frames:
                origin = root.copy()
            row = [root-origin, unit("Hips","Neck"), unit("LeftArm","RightArm"),
                   unit("Neck","Head"), unit("LeftUpLeg","RightUpLeg")]
            for s in ("Right","Left"):
                row.extend([unit(s+"Arm",s+"ForeArm"),unit(s+"ForeArm",s+"Hand")])
            for s in ("Right","Left"):
                row.extend([unit(s+"UpLeg",s+"Leg"),unit(s+"Leg",s+"Foot"),
                            unit(s+"Foot",s+"ToeBase"),xyz(point(s+"Foot")-point("Hips"))*scale])
            if roo:
                for i in range(1,6):
                    row.append(unit(f"tail_{i}", f"tail_{i+1}" if i < 5 else "tail_tip"))
            frames.append([[round(x,6) for x in v] for v in row])
        if len(frames) < 3:
            raise ValueError(f"Static clip {name}")
        print(name, len(frames), flush=True)
        result[name] = frames
    return result


if __name__ == '__main__':
    source, dest = [Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]]
    clips = {}
    for path in [source/'kangaroo.glb', source/'clinch/18_05.bvh', source/'clinch/19_05.bvh',
                 *sorted((source/'human').glob('*.fbx'))]:
        clips.update(extract(path))
    dest.write_text(json.dumps({'fps':FPS, 'clips':clips}, allow_nan=False, separators=(',',':')))
