"""Recompute both arms by forward kinematics from the archived BVH/GLB.
Requires Python 3, NumPy, SciPy and the Godot 4.8 executable on PATH.
Handles the fixed node names and channel layouts of these two releases.
"""
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import zipfile

import numpy as np
from scipy.spatial.transform import Rotation


def bvh(raw):
    skeleton, motion = raw.decode().split("MOTION")
    parents, offsets, channels, stack = {}, {}, {}, []
    for line in skeleton.splitlines():
        words = line.split()
        if not words:
            continue
        op = words[0]
        if op in ("ROOT", "JOINT", "End"):
            node = words[1]
            if node != "Site":
                parents[node] = stack[-1] if stack else None
        elif op == "{":
            stack.append(node)
        elif op == "}":
            stack.pop()
        elif op == "OFFSET" and node != "Site":
            offsets[node] = np.asarray(words[1:], float) * .01
        elif op == "CHANNELS":
            channels[node] = words[2:]
    lines = motion.strip().splitlines()
    rate = round(1 / float(lines[1].split()[-1]))
    data = np.loadtxt(lines[2:])
    points, rotations = {}, {}
    start = 0
    for name, parent in parents.items():
        end = start + len(channels[name])
        order = "".join(axis[0] for axis in channels[name][-3:])
        local = Rotation.from_euler(order, data[:, end-3:end], degrees=True).as_matrix()
        if parent:
            points[name] = points[parent] + rotations[parent] @ offsets[name]
            rotations[name] = rotations[parent] @ local
        else:
            points[name] = data[:, start:start+3] * .01
            rotations[name] = local
        start = end
    return points, rate


def glb(raw):
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+size])
    buf = raw[28+size:]
    anim = doc["animations"][0]
    tracks, points = {}, {}

    def array(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        columns = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        offset = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        if a["componentType"] != 5126 or "byteStride" in view:
            raise ValueError("Unexpected GLB storage")
        return np.frombuffer(buf, "<f4", a["count"] * columns, offset).reshape(-1, columns).astype(float)

    for ch in anim["channels"]:
        sampler = anim["samplers"][ch["sampler"]]
        times = array(sampler["input"])[:, 0]
        np.testing.assert_allclose(times, np.arange(len(times)) / 30., atol=.0001)
        tracks[ch["target"]["node"], ch["target"]["path"]] = array(sampler["output"])

    def visit(i, basis, origin):
        node = doc["nodes"][i]
        q = tracks.get((i, "rotation"), node.get("rotation", [0, 0, 0, 1]))
        t = tracks.get((i, "translation"), node.get("translation", [0, 0, 0]))
        pos = origin + np.einsum("...ij,...j->...i", basis, t)
        points[node["name"]] = pos
        frame = (basis @ Rotation.from_quat(q).as_matrix()) * np.asarray(node.get("scale", [1., 1., 1.]))
        for child in node.get("children", []):
            visit(child, frame, pos)

    for index in doc["scenes"][0]["nodes"]:
        visit(index, np.eye(3), np.zeros(3))
    joints = {}
    for side in ("Right", "Left"):
        for joint, node in zip(("Arm", "ForeArm", "Hand"), ("upperarm", "lowerarm", "hand")):
            joints[side + joint] = points[node + "_" + side[0].lower()]
    return joints, 30


def check():
    root = Path(__file__).resolve().parents[1]
    command = [sys.argv[1] if len(sys.argv) > 1 else "godot", "--headless", "--path",
               str(root), "--script", "res://scripts/read_arm_keys.gd"]
    log = subprocess.check_output(command, text=True, encoding="utf-8")
    keys = [json.loads(row[9:]) for row in log.splitlines() if row.startswith("ARM_KEYS ")]
    count = 0
    extra = 0
    steps = 0
    with zipfile.ZipFile(root / "docs" / "ArmSources.zip") as archive:
        sources = {n for n in archive.namelist() if n.endswith((".bvh", ".glb"))}
        if len(keys) != 35 or {row[0] for row in keys} != sources:
            raise ValueError("Clip list differs")
        for path, digest, step, frames in keys:
            raw = archive.read(path)
            if hashlib.sha256(raw).hexdigest() != digest:
                raise ValueError(path)
            points, rate = bvh(raw) if path.endswith(".bvh") else glb(raw)
            np.testing.assert_allclose(step, 1. / rate, atol=.00001)
            tracks = []
            for side in ("Right", "Left"):
                for start, end in (("Arm", "ForeArm"), ("ForeArm", "Hand")):
                    diff = points[side + end] - points[side + start]
                    unit = diff / np.linalg.norm(diff, axis=1, keepdims=True)
                    tracks.append(unit[:, [2, 1, 0]] * [1, 1, -1])
            if "_Duck" in path or "_BodyHook" in path:
                hips = points["Hips"]
                for axis in (hips-hips[0], points["Head"]-hips, points["RightArm"]-points["LeftArm"]):
                    tracks.append(axis[:, [2, 1, 0]] * [1, 1, -1])
                extra += len(frames) * 3
            if any(k in path for k in ("_Advance", "_Retreat", "_SideStep")):
                for joint in ("RightFoot", "LeftFoot", "Hips"):
                    delta = points[joint] - points[joint][0]
                    tracks.append(delta[:, [2, 1, 0]] * [1, 1, -1])
                steps += len(frames) * 3
            np.testing.assert_allclose(frames, np.stack(tracks, axis=1), atol=.000002, err_msg=path)
            count += len(frames)
    print(f"Verified {len(keys)} clips, {count} original frames, {count * 4} arm keys, {extra} torso keys, {steps} footwork keys")


if __name__ == "__main__":
    check()
