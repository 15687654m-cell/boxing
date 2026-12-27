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
            clip.setdefault(target["node"],{})[target["path"]] = [times,values,mode]
        result["clips"][anim["name"]]=clip
        print("SOURCE_CLIP", anim["name"], len(clip))
    assert len(result["clips"])>=8
    return result

if __name__=="__main__":
    Path(sys.argv[2]).write_text(json.dumps(read_clips(sys.argv[1]),separators=(',',':')))
