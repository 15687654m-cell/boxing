"""Read only local glTF float channels from the CC0 kangaroo. No mesh or skin data."""
from pathlib import Path
import struct
import json
import hashlib
import sys
import math

def read_clips(source):
    raw = Path(source).read_bytes()
    if hashlib.sha256(raw).hexdigest() != "f7e96b198bb4bc06dbc1e8957432b5d0f347afce57a00a509dcf268a42fdca9d":
        raise ValueError("CC0 source changed. Check its tracks before updating the checksum.")
    magic, version, size, n, typ = struct.unpack_from("<4s4I", raw)
    assert magic == b"glTF" and version == 2 and size == len(raw) and typ == 0x4e4f534a
    doc = json.loads(raw[20:20+n])
    total, chunk = struct.unpack_from("<II", raw, 20+n)
    assert chunk == 0x004e4942 and 28+n+total <= size
    data = memoryview(raw)[28+n:28+n+total]
    def array(aid):
        acc = doc["accessors"][aid]
        view = doc["bufferViews"][acc["bufferView"]]
        assert view["buffer"] == 0 and acc["componentType"] == 5126 and "sparse" not in acc
        dim = {"VEC3":3,"VEC4":4,"SCALAR":1}[acc["type"]]
        stride = view.get("byteStride", dim*4)
        start = view.get("byteOffset",0)+acc.get("byteOffset",0)
        assert acc["count"] < 10000 and start >= 0 and stride >= dim*4
        result = []
        for i in range(acc["count"]):
            v = struct.unpack_from("<"+"f"*dim, data, start + i*stride)
            assert all(math.isfinite(x) for x in v)
            result.append([round(x,7) for x in v] if dim > 1 else round(v[0],7))
        return result

    nodes = [{k:node[k] for k in ("name","rotation","translation","children","scale") if k in node} for node in doc["nodes"]]
    result = {"sha256":hashlib.sha256(raw).hexdigest(),"nodes":nodes, "clips":{}}
    print('KANGAROO',result['sha256'])
    for anim in doc["animations"]:
        clip = {}
        for chan in anim["channels"]:
            target=chan["target"]
            if target["path"] not in ("translation","rotation"):continue
            track=anim["samplers"][chan["sampler"]]
            mode = track.get("interpolation","LINEAR")
            assert mode in ("LINEAR","STEP","CUBICSPLINE"), mode
            times=array(track["input"])
            values=array(track["output"])
            assert len(times)*(3 if mode=="CUBICSPLINE" else 1)==len(values)
            clip.setdefault(str(target["node"]),{})[target["path"]] = [times,values,mode]
        result["clips"][anim["name"]]=clip
        print("SOURCE_CLIP", anim["name"], len(clip))
    assert len(result["clips"])>=8
    return result


# These tracks are baked at 30 Hz. Work at the original keys, then let
# Godot interpolate the retargeted controls on the combat clock.
FPS = 30

def key(track, i):
    times, values, mode = track
    if mode == 'STEP':
        return values[-1] if i == round(times[-1]*FPS) else values[0]
    assert mode == 'LINEAR'
    if len(times) == 2:
        u = i/(times[-1]*FPS)
        return [a+(b-a)*u for a,b in zip(*values)]
    assert abs(times[i]*FPS-i) < 0.001
    return values[i]


def sub(a,b):
    return [x-y for x,y in zip(a,b)]


def cross(a,b):
    return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]


def rotate(q,v):
    # glTF stores quaternion components as x,y,z,w.
    den = sum(x*x for x in q)
    t = cross(q,v)
    return [x+2*(q[3]*y+z)/den for x,y,z in zip(v,t,cross(q,t))]


def pose(nodes,clip,i):
    out = {}
    def visit(j, parent, chain):
        node = nodes[j]
        assert node.get('scale',[1,1,1]) == [1,1,1]
        channels = clip[str(j)]
        v = key(channels['translation'],i)
        for q in reversed(chain):
            v = rotate(q,v)
        pos = [x+y for x,y in zip(parent,v)]
        out[node['name']] = pos
        for child in node.get('children',[]):
            visit(child, pos, chain+[key(channels['rotation'],i)])
    visit(next(j for j,n in enumerate(nodes) if n['name']=='root'), [0,0,0], [])
    return out

# Inclusive ranges in the original clips. In Box_Combo, trim the separate
# hook and kick after the paired jabs. Hit finishes settling at frame 45.
CUTS = {
    'Idle': (0,90), 'Hop': (0,18), 'Hop_Fast': (0,14),
    'Box': (14,29), 'Box_Combo': (14,38), 'Hit': (0,45), 'Tail_Kick': (0,60),
}


def controls(p):
    def angle(tip,base):
        _,y,z = sub(p[tip],p[base])
        return math.atan2(z,y)

    x,_,z = sub(p['upperarm_l'],p['upperarm_r'])
    body = [angle('neck','hips'), math.atan2(z,x), p['hips'][1]]
    # Relative to the skull so that nodding does not rotate the ears twice.
    muzzle = math.pi/2-angle('head_tip','head')
    face = [muzzle] + [angle('ear_tip_'+s,'ear_1_'+s)+muzzle for s in 'rl']
    # Change in sagittal angles about the shoulder and elbow in the guard.
    arms = [angle('forearm_l','upperarm_l'), angle('hand_l','forearm_l'),
            p['tail_tip'][1]-p['hips'][1]]
    return body, face, arms


def directions(p,side):
    def axis(tip,base):
        x,y,z = sub(p[tip+'_'+side],p[base+'_'+side])
        length = math.sqrt(x*x+y*y+z*z)
        # +Z forward and +X left in the source become -X and +Z in the game.
        return [-z/length,y/length,x/length]
    return (axis('forearm','upperarm'),axis('hand','forearm'))


def bake(data):
    lines = ['extends RefCounted',
             '## Generated by scripts/bake_rocky.py from the CC0 afk.ai kangaroo.',
             '## Samples at 30 Hz, in radians and metres. See credits/RockyMotion.md.',
             'const CLIPS = {']
    for name,(first,last) in CUTS.items():
        clip = data['clips'][name]
        def frame(i):
            return pose(data['nodes'],clip,i)
        neutral = controls(frame(first))
        lines.append('\t"'+name+'": [')
        for i in range(first,last+1):
            p = frame(i)
            row = [sub(a,b) for a,b in zip(controls(p),neutral)]
            # Unwrap angles when the upper arm crosses the downward vertical.
            row[2][:2] = [math.remainder(a, math.tau) for a in row[2][:2]]
            if name in ('Box','Box_Combo'):
                row = row[:2] + list(directions(p,'l')) + list(directions(p,'r'))
            if name == 'Tail_Kick':
                _,y,z = sub(p['foot_l'],p['hips'])
                row.append([z,y,sub(p['toe_l'],p['foot_l'])[1]])
            vectors = ['Vector3('+','.join(str(round(x,4)) for x in v)+')' for v in row]
            lines.append('\t\t['+', '.join(vectors)+'],')
        lines.append('\t],')
    return '\n'.join(lines+['}', ''])


if __name__ == '__main__':
    source = read_clips(sys.argv[1])
    Path(sys.argv[2]).write_text(bake(source), encoding='utf-8')
