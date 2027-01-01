"""Blender 4.3 --background --factory-startup --python scripts/sample_mixamo.py -- folder output.json
Source filenames identify the boxing action, e.g. JabLeft.fbx.
"""
import bpy
import sys
import json
import math
from pathlib import Path
from mathutils import Vector

def capture(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.fbx(filepath=str(path), use_anim=True, anim_offset=0.0, use_image_search=False)
    arm = next((o for o in scene.objects if o.type=='ARMATURE' and o.animation_data and o.animation_data.action), None)
    if arm is None:
        raise ValueError(f"{path.name} has no animated armature")
    bones = {p.name.rsplit(':',1)[-1].removeprefix('mixamorig_'):p for p in arm.pose.bones}
    first,last = arm.animation_data.action.frame_range
    hz = scene.render.fps / scene.render.fps_base
    if last-first < 1:
        raise ValueError(f"Static pose in {path.name}")
    def pos(key):
        return arm.matrix_world @ bones[key].head
    up = Vector((0,0,1))
    # Derive forward from the rest skeleton toe direction. The attacker's
    # local axes in the game are X forward, Y up, Z to their right.
    def bind(name):
        return arm.matrix_world @ bones[name].bone.head_local
    right = bind('RightUpLeg') - bind('LeftUpLeg')
    right.z=0
    right.normalize()
    front = right.cross(up).normalized()
    if 'RightToeBase' in bones and (bind('RightToeBase') - bind('RightFoot')).dot(front) < 0:
        front.negate()
    scale = 0.9/max(0.01,(bind('Hips')-bind('RightFoot')).length)
    def xyz(v):
        return Vector((front.dot(v), v.z, right.dot(v)))
    def unit(a,b):
        v=xyz(pos(b)-pos(a))
        if v.length < 1e-6:
            raise ValueError(f"Degenerate segment {a}–{b}")
        return v.normalized()
    seconds = (last-first)/hz
    frames=[]
    for f in range(round(seconds*60)+1):
        frame=min(last,first+f*hz/60)
        scene.frame_set(math.floor(frame),subframe=frame-math.floor(frame))
        row=[]
        for side in ['Right','Left']:
            row.extend([unit(side+'Arm',side+'ForeArm'),unit(side+'ForeArm',side+'Hand')])
        row.extend([unit('Hips','Neck'), unit('LeftArm','RightArm'), unit('Neck','Head')])
        for side in ['Right','Left']:
            row.extend([xyz(pos(side+'Foot')-pos('Hips'))*scale, unit(side+'UpLeg',side+'Leg')])
        row.append(xyz(pos('Hips'))*scale)
        frames.append([[round(x,6) for x in v] for v in row])
    for row in frames:
        row[-1] = [round(a-b,6) for a,b in zip(row[-1],frames[0][-1])] if row is not frames[0] else row[-1]
    frames[0][-1]=[0.,0.,0.]
    return frames

if __name__ == '__main__':
    source,destination=map(Path,sys.argv[sys.argv.index('--')+1:])
    clips={}
    for path in sorted(source.iterdir()):
        if path.suffix.lower()!='.fbx':
            continue
        if path.stem in clips:
            raise ValueError('Duplicate motion: '+path.stem)
        clips[path.stem]=capture(path.resolve())
        print(path.name,len(clips[path.stem]),'frames')
    if not clips:
        raise ValueError("No motion files found")
    destination.write_text(json.dumps({'fps':60,'clips':clips},allow_nan=False,separators=(',',':')))
